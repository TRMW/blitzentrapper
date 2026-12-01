# Counts a person's page view once their browser has loaded the site's
# JavaScript and run page_view.js (see ApplicationController#
# add_page_view_beacon). The page's counters travel in a signed token, so this
# only confirms that a real browser loaded the page; it can't be used to make
# up page views.
class PageViewsController < ApplicationController
  skip_forgery_protection
  skip_after_action :count_page_view

  TOKEN_LIFETIME = 1.hour

  def self.token_for(counters)
    verifier.generate(counters, expires_in: TOKEN_LIFETIME, purpose: :page_view)
  end

  def self.verifier
    Rails.application.message_verifier(:page_view)
  end

  def create
    counters = self.class.verifier.verified(params[:token].to_s, purpose: :page_view)
    # The browser that runs the script must still look like a person (a
    # crawler that renders pages, like Googlebot, would be caught at render).
    if counters.is_a?(Hash) && counters["agent"] == "Person" && !own_visit? &&
        PageView.new(user_agent: request.user_agent, referrer: nil, path: nil).person?
      record_page_view(counters)
    end
    head :no_content
  rescue StandardError => e
    Rails.logger.warn("page view beacon failed: #{e.class}: #{e.message}")
    head :no_content
  end
end
