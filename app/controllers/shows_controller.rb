require "open-uri"

class ShowsController < ApplicationController
  # What shows/_shows_table reads for each show (setlist and comment callouts).
  # Without it a year's archive runs several queries per show.
  SHOWS_TABLE_PRELOADS = [ :posts, :archive_recordings, { setlistings: :song } ].freeze

  before_action :store_location, only: :show
  # setlistfm is data the show page fetches, not a page view.
  skip_after_action :count_page_view, only: [ :setlistfm, :year_setlistfm ]
  before_action :require_admin, only: [ :new, :create, :edit, :destroy, :admin, :refresh ]
  # Any signed-in user can edit a setlist; see #show_params for what else
  # only admins can change.
  before_action :require_user_for_update, only: :update

  def index
    @shows_months = Show.today_forward.includes(SHOWS_TABLE_PRELOADS).group_by { |show| show.date.beginning_of_month }
    expires_in 10.minutes, public: true
    expires_now if params[:refresh]
  end

  def archive_index
    @year = Show.archive_starting_year
    get_year_variables
    render :archive
  end

  def admin
    @shows = Show.order(date: :desc)
  end

  def year
    @year = params[:year].to_i
    get_year_variables
    render :archive
  end

  def show
    @show = Show.includes(setlistings: :song, posts: { user: { avatar_attachment: :blob } }).find(params[:id])
    @posts = @show.posts.select { |post| post.visible_to?(current_user, admin: is_admin) }
    @user = User.new
  end

  # The show's setlist from setlist.fm as JSON, fetched by the setlist
  # widget (app/javascript/setlist) after the page loads, so the page never
  # waits on setlist.fm. 204 when there's nothing to show.
  def setlistfm
    show = Show.find(params[:id])
    response.set_header("X-Robots-Tag", "noindex")
    setlist = SetlistFm.setlist_for(show) if helpers.show_setlistfm?(show)
    return head :no_content unless setlist

    expires_in 1.hour, public: true
    render json: setlist
  end

  # Which of a year's archived shows have a setlist on setlist.fm but none of
  # our own, as JSON, so the archive page can add their "setlist!" badges
  # after it loads (app/javascript/tour_map.js).
  def year_setlistfm
    response.set_header("X-Robots-Tag", "noindex")
    shows = Show.by_year(Date.new(params[:year].to_i)).includes(setlistings: :song)
                .reject { |show| show.setlistings.first&.song.present? }
    matches = SetlistFm.shows_with_setlists(shows).map { |show| { id: show.id, url: show_path(show) } }

    expires_in 1.hour, public: true
    render json: { shows: matches }
  end

  def new
    @show = Show.new
  end

  def create
    @show = Show.new(show_params)
    if @show.save
      redirect_to @show, notice: "Successfully created show."
    else
      render :new
    end
  end

  def edit
    @show = Show.find(params[:id])
  end

  def update
    @show = Show.find(params[:id])

    previous_titles = AdminMailer.setlist_titles(@show) if show_params.has_key? :setlistings

    # The setlist editor has `setlistings` and `songs` but we need to call
    # them `setlistings_attributes` and `song_attributes` for save to work
    if show_params.has_key? :setlistings
      setlistings_params = show_params.delete(:setlistings)
      encore = show_params.delete(:encore)
      setlistings_params.each do |setlisting_param|
        if setlisting_param.has_key? :song
          setlisting_param[:song_attributes] = setlisting_param.delete(:song)
        end
      end
      filtered_attrs, adjusted_encore = build_setlistings_attributes(
        setlistings_params,
        encore
      )
      show_params[:setlistings_attributes] = filtered_attrs
      show_params[:encore] = adjusted_encore if adjusted_encore.present?
    end

    if @show.update(show_params)
      notify_admins_of_setlist(previous_titles) if previous_titles
      if request.xhr?
        render json: { status: :true }
      else
        redirect_to @show, notice: "Successfully updated show."
      end
    else
      if request.xhr?
        render json: { status: 422, errors: @show.errors.full_messages }
      else
        render :show
      end
    end
  end

  def destroy
    @show = Show.find(params[:id])
    @show.destroy
    redirect_to shows_url(refresh: true), notice: "Successfully destroyed show."
  end

  # Errors talking to Bandsintown that should send the admin back with a
  # message instead of a 500 page.
  BANDSINTOWN_ERRORS = [
    OpenURI::HTTPError, SocketError, Timeout::Error, SystemCallError,
    OpenSSL::SSL::SSLError, JSON::ParserError, Show::BandsintownNotConfigured
  ].freeze

  def refresh
    flash_string = Show.get_shows
    redirect_to shows_url(refresh: true), notice: flash_string
  rescue *BANDSINTOWN_ERRORS => e
    Rails.error.report(e, handled: true)
    redirect_to shows_admin_path,
                alert: "Couldn't import shows from Bandsintown (#{e.message}). Nothing was changed."
  end

  def search
    query = params[:query].strip if params[:query]

    if query and request.xhr?
      # ILIKE for case-insensitive PostgreSQL search
      @shows = Show.where("city ILIKE ? OR venue ILIKE ?", "%#{query}%", "%#{query}%").order(date: :desc).includes(SHOWS_TABLE_PRELOADS)
      render partial: "search_results", layout: false
    end
  end

  private

  # Emails the admins (ADMIN_EMAIL) when a member enters or changes a setlist.
  def notify_admins_of_setlist(previous_titles)
    return unless AdminMailer.enabled? && !AdminMailer.recipient?(current_user)
    return if AdminMailer.setlist_titles(@show) == previous_titles

    AdminMailer.setlist_entered(@show, current_user, previous_titles).deliver_later
  rescue StandardError => e
    # A mail problem must never stop a setlist saving.
    logger.error("Admin email for setlist of show #{@show.id} failed: #{e}")
    Sentry.capture_exception(e) if defined?(Sentry)
  end

  # Splits the setlistings params sent from the React setlist editor into
  # the attributes that should actually be persisted, and adjusts the encore
  # position if needed.
  #
  # - Existing records (real database id) are always kept so they can be
  #   updated or destroyed as normal.
  # - Temporary records (temp_* id, built in-memory by
  #   Show#setlistings_with_blanks for the drag-and-drop UI) are only kept
  #   if the user actually filled them in with a song. The temp id is
  #   stripped so ActiveRecord treats them as new records to create.
  # - Untouched temporary blanks are discarded entirely.
  #
  # Returns [filtered_setlistings, adjusted_encore_position]
  def build_setlistings_attributes(setlistings_params, encore_position)
    filtered = []
    kept_indices = []

    setlistings_params.each_with_index do |setlisting_param, original_index|
      id = setlisting_param[:id]

      if id.present? && !temp_setlisting_id?(id)
        filtered << setlisting_param
        kept_indices << original_index
      elsif setlisting_filled_in?(setlisting_param)
        filtered << setlisting_param.except(:id)
        kept_indices << original_index
      end
    end

    # Adjust encore position: if it pointed to a filtered-out item, find
    # the closest item that was kept
    adjusted_encore = encore_position
    if encore_position.present? && !kept_indices.include?(encore_position)
      # Find the closest kept index at or after the original encore position
      adjusted_encore = kept_indices.find { |idx| idx >= encore_position }
      # If none found after, use the last one
      adjusted_encore ||= kept_indices.last
      # Convert original index to new filtered index
      adjusted_encore = kept_indices.index(adjusted_encore) if adjusted_encore.present?
    elsif encore_position.present? && kept_indices.include?(encore_position)
      # Map old index to new index in filtered array
      adjusted_encore = kept_indices.index(encore_position)
    end

    [ filtered, adjusted_encore ]
  end

  def temp_setlisting_id?(id)
    id.to_s.start_with?("temp_")
  end

  def setlisting_filled_in?(setlisting_param)
    song_attributes = setlisting_param[:song_attributes]

    return true if song_attributes.present? && song_attributes[:title].present?

    setlisting_param[:song_id].present?
  end

  # Admins can change any show attribute. Other signed-in users can only
  # change the setlist (via the React setlist editor), so everything else
  # is dropped. Memoized because #update rewrites the hash in place.
  def show_params
    # TODO: Enumerate allowable params instead of relying on permit!
    @show_params ||= begin
      permitted = params.require(:show).permit!
      is_admin ? permitted : permitted.slice(:setlistings, :encore)
    end
  end

  def require_user_for_update
    return if current_user
    return head(:unauthorized) if request.xhr?

    require_user
  end

  def get_year_variables
    @shows_months = Show.by_year(Date.new(@year)).includes(SHOWS_TABLE_PRELOADS).group_by { |show| show.date.beginning_of_month }
    @years = Show.archive_starting_year.downto(2007)
  end
end
