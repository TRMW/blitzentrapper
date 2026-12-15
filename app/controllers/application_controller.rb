class ApplicationController < ActionController::Base
  protect_from_forgery

  helper :all
  EXCLUDE_TRAFFIC_COOKIE = "exclude_from_traffic".freeze

  after_action :count_page_view

  # A page number that isn't a positive whole number (bots send things like
  # ?page=gravitysmtp-settings) is a missing page, not a server error.
  rescue_from WillPaginate::InvalidPage, with: :render_404

  helper_method :current_user_session, :current_user, :is_admin, :is_webmaster, :is_band_member, :is_team_member, :is_current_user

  def not_found
    render_404
  end

  private
    # Lograge adds these to each request's log line (see
    # config/environments/production.rb): who made it, when the action looked
    # up the signed-in user, and a summary of what an admin's save changed
    # (@edit_summary), so the logs show who edited the design and pages.
    def append_info_to_payload(payload)
      super
      payload[:user] = @current_user.login if defined?(@current_user) && @current_user
      payload[:edit] = @edit_summary if @edit_summary
    end

    # Feeds the traffic dashboard (/admin/traffic) and the weekly traffic
    # report: counts successful page and feed views in TrafficCount and sends
    # the same counters to Sentry as a "Page view" log. Never lets a counting
    # problem break the page.
    #
    # Crawlers are counted right away. A page that looks like a person's view
    # is only counted once the browser runs the small script added to the
    # page (see PageViewsController): scrapers that pose as browsers fetch
    # the HTML but don't run JavaScript.
    def count_page_view
      return unless request.get? && response.status == 200 && !request.xhr?
      return unless request.format.html? || request.format.atom?
      return if own_visit?

      view = PageView.new(
        user_agent: request.user_agent, referrer: request.referer,
        path: request.path, host: request.host,
        ip: ClientIp.for(request),
        country: request.headers["CF-IPCountry"],
        accept_language: request.format.html? ? request.headers["Accept-Language"] : :unchecked,
        session_cookie: request.cookies.key?(Rails.application.config.session_options[:key])
      )
      counters = view.counters
      if view.person? && request.format.html?
        add_page_view_beacon(counters)
      else
        record_page_view(counters)
      end
    rescue StandardError => e
      Rails.logger.warn("count_page_view failed: #{e.class}: #{e.message}")
    end

    def record_page_view(counters)
      TrafficCount.increment(counters)
      log_page_view_to_sentry(counters)
    end

    # Adds the page's counters, signed so they can't be made up, before
    # </body>. page_view.js (part of application.js) posts them back to
    # PageViewsController. It lives in the external script on purpose:
    # scrapers that run JavaScript but skip loading the page's scripts and
    # stylesheets never send it.
    def add_page_view_beacon(counters)
      body = response.body
      return unless (index = body.rindex("</body>"))

      tag = helpers.tag.div(hidden: true, id: "page-view",
                            data: { token: PageViewsController.token_for(counters), url: page_views_path })
      response.body = body.dup.insert(index, tag)
    end

    # Admins (band and team) don't count as traffic. Once an admin signs in,
    # their browser keeps a cookie for a year so their visits are skipped
    # even after they sign out.
    def own_visit?
      if is_admin
        cookies[EXCLUDE_TRAFFIC_COOKIE] = { value: "1", expires: 1.year.from_now, httponly: true }
        true
      else
        cookies[EXCLUDE_TRAFFIC_COOKIE].present?
      end
    end

    # One structured "Page view" log per page (agent, source, referrer,
    # referrer_link, search_term, country, landing, page; no IPs) for the weekly traffic report to
    # aggregate in Sentry. Set SENTRY_PAGE_VIEW_LOGS=0 to stop sending them.
    def log_page_view_to_sentry(counters)
      return unless defined?(Sentry) && Sentry.initialized?
      return if ENV["SENTRY_PAGE_VIEW_LOGS"] == "0"

      Sentry.logger.info("Page view", **counters.symbolize_keys)
    end

    def current_user_session
      return @current_user_session if defined?(@current_user_session)
      @current_user_session = UserSession.find
    end

    def current_user
      return @current_user if defined?(@current_user)
      @current_user = current_user_session && current_user_session.user
    end

    def is_admin
      current_user.present? && (current_user.login == "Matt" || is_eric(current_user))
    end

    # Matt, who runs the site: only he sees the shows, traffic and moderation
    # links in the admin bar (Eric has no use for them).
    def is_webmaster
      current_user.present? && current_user.login == "Matt"
    end

    def is_band_member(user)
      user = user || current_user
      is_eric(user) || [ "michael.james", "marty", "Mentok", "Brian Trapper", "Ross McLochness" ].include?(user.login)
    end

    def is_eric(user)
      [ "earley", "eearley", "E. Earley", "earleytrapper" ].include? user.login
    end

    def is_team_member(user)
      user = user || current_user
      [ "Matt", "Sara" ].include? user.login
    end

    def is_current_user(user)
      current_user && current_user.login == user.login
    end

    def require_user
      unless current_user
        store_location
        redirect_to new_user_session_url, alert: "You must be logged in to access that page"
        false
      end
    end

    def require_no_user
      if current_user
        store_location
        redirect_to account_url, alert: "You must be logged out to access that page"
        false
      end
    end

    # Also marks the page as an admin page, which the layout shows without
    # the header logo.
    def require_admin
      @admin_page = true
      unless is_admin
        redirect_to root_path, alert: "You must be an admin in to access that page"
        false
      end
    end

    def store_location
      session[:return_to] = request.fullpath
    end

    def redirect_back_or_default(default)
      redirect_to(session[:return_to] || default)
      session[:return_to] = nil
    end

    def redirect_to_forum
      flash[:error] = "Sorry, that page is broken right now. Check out the forum instead?"
      redirect_to topics_url
    end

    # What to tell someone whose post went to the moderation queue.
    def held_notice(post)
      return unless post&.held?

      logger.info "Held post #{post.id} by #{post.user.login} for review: #{post.held_reason}"
      "Thanks! Since this is your first post, a moderator will check it before everyone can see it. That usually takes less than a day."
    end

    def render_404
      render file: Rails.public_path.join("404.html"), status: :not_found, layout: false
    end

  protected
    # taken from https://github.com/binarylogic/authlogic/blob/v4.4.2/README.md#2d-csrf-protection
    def handle_unverified_request
      fail ActionController::InvalidAuthenticityToken
    end
end
