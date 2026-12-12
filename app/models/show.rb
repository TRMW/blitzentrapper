class Show < ActiveRecord::Base
  has_many :setlistings, -> { order :position }, dependent: :destroy
  has_many :songs, -> { order "setlistings.position" }, through: :setlistings
  has_many :posts, -> { order :created_at }, as: :postable, dependent: :destroy
  # The foreign key clears show_id when a show is deleted, so the nightly sync
  # can match the recording again.
  has_many :archive_recordings, dependent: :nullify
  validates_presence_of :city, :venue, :date

  accepts_nested_attributes_for :setlistings, allow_destroy: true
  accepts_nested_attributes_for :posts

  scope :today_forward, -> { where("(date >= ? OR enddate >= ?) AND visible = ? AND festival_dupe = ?", Date.today, Date.today, true, false).order(:date) }
  scope :by_year, ->(d) { where("(date >= ? AND date <= ? AND date <= ?) AND visible = ? AND festival_dupe = ?", d, d.end_of_year, Date.today, true, false).order(:date) }

  # Recordings for the player, best source first.
  def visible_recordings
    ArchiveRecording.in_player_order(archive_recordings.select(&:visible?))
  end

  def recording?
    archive_recordings.any?(&:visible?)
  end

  def coordinates?
    Show.real_coordinates?(latitude, longitude)
  end

  # Two shows this far apart (km) aren't in the same city, even with the same
  # name: Portland, OR and Portland, ME.
  SAME_CITY_KM = 80

  # Other shows already played in this show's city, newest first.
  def past_shows_in_same_city
    return Show.none if city.blank?

    candidates = Show.where(visible: true, festival_dupe: false)
      .where("LOWER(TRIM(city)) = ?", city.strip.downcase)
      .where("date < ?", Date.today)
      .where.not(id: id)
      .includes(:posts, :archive_recordings, setlistings: :song)
      .order(date: :desc, id: :desc)
    candidates.select { |show| near?(show) }
  end

  # Returns saved setlistings plus in-memory blank setlistings to fill up to 25 total
  # This provides a UI-friendly view with blank rows for users to fill in without
  # persisting empty rows to the database. The association is already ordered
  # by position; calling .order here would requery and drop the songs that
  # ShowsController#show preloads, loading each song on its own (N+1).
  def setlistings_with_blanks
    saved = setlistings.to_a
    blank_count = [ 0, 25 - saved.length ].max

    blank_count.times do
      saved << Setlisting.new(show_id: id)
    end

    saved
  end

  # Override to_json to use setlistings_with_blanks by default
  def to_json(options = {})
    return super(options) unless should_use_blanks?(options)

    serialize_with_blank_setlistings(options)
  end

  private

  def near?(other)
    return true unless coordinates? && other.coordinates?

    coords = [ latitude, longitude, other.latitude, other.longitude ]
    Show.distance_km(*coords.map(&:to_f)) <= SAME_CITY_KM
  end

  def should_use_blanks?(options)
    options[:include] && options[:include][:setlistings]
  end

  def serialize_with_blank_setlistings(options)
    options = options.dup
    options[:include] = options[:include].dup
    setlistings_config = options[:include].delete(:setlistings)

    attrs = attributes.dup
    attrs["setlistings"] = setlistings_with_blanks.map do |s|
      s.as_json(setlistings_config || {})
    end

    attrs.to_json
  end

  # With no date, imports upcoming shows and past ones, so a show that
  # happened while the sync wasn't running still gets added. Bandsintown's
  # past list goes back about a year.
  def self.get_shows(date = nil)
    saved_shows = []
    bit_shows = if date
      fetch_bandsintown_shows(date)
    else
      (fetch_bandsintown_shows("upcoming") + fetch_bandsintown_shows("past")).uniq { |show| show["id"] }
    end
    process_bandsintown_shows(bit_shows, saved_shows)
    log_import_summary(bit_shows, saved_shows)
  end

  def self.archive_starting_year
    archive_year = by_year(Date.today.beginning_of_year).first
    archive_year ? Date.today.year : Date.today.year - 1
  end

  BANDSINTOWN_EVENTS_URL =
    "https://rest.bandsintown.com/artists/Blitzen%20Trapper/events".freeze

  # Raised when the Bandsintown API key isn't configured.
  class BandsintownNotConfigured < StandardError; end

  # Bandsintown only answers requests that carry the API key it issued for
  # the artist (Bandsintown for Artists > Settings > General > Get API Key).
  # Any other app_id gets a 403.
  def self.bandsintown_app_id
    ENV["BANDSINTOWN_APP_ID"].presence ||
      raise(BandsintownNotConfigured, "BANDSINTOWN_APP_ID is not set")
  end

  # date can be "upcoming" (the default), "past", "all" or a range such as
  # "2015-05-05,2017-05-05".
  def self.fetch_bandsintown_shows(date)
    query = { app_id: bandsintown_app_id, date: date.presence }.compact.to_query
    response = URI.open("#{BANDSINTOWN_EVENTS_URL}?#{query}",
                        open_timeout: 10, read_timeout: 30).read
    JSON.parse(response)
  end

  def self.process_bandsintown_shows(bit_shows, saved_shows)
    bit_shows.each do |received_show|
      show = find_or_initialize_by(bit_id: received_show["id"])

      next if show.manual?

      new_show = show.new_record?
      update_show_from_bandsintown(show, received_show)
      saved = save_imported_show(show, received_show)
      saved_shows << show.id if new_show && saved
    end
  end

  # One bad event (say, a livestream with no city) shouldn't stop the rest
  # of the import: log it, report it, and carry on.
  def self.save_imported_show(show, received_show)
    return true if show.save

    message = "Skipped Bandsintown event #{received_show["id"]}: " \
              "#{show.errors.full_messages.to_sentence}"
    logger.warn message
    Rails.error.report(ActiveRecord::RecordInvalid.new(show), handled: true,
                       context: { bandsintown_event_id: received_show["id"] })
    false
  end

  def self.update_show_from_bandsintown(show, received_show)
    datetime = received_show["datetime"].split("T")
    show.date = datetime.first
    show.time = datetime.last
    show.venue = received_show["venue"]["name"]

    update_ticket_link(show, received_show)
    update_location_info(show, received_show)
    update_bandsintown_id(show, received_show)
  end

  def self.update_ticket_link(show, received_show)
    ticket_offer = Array(received_show["offers"]).find do |offer|
      offer["type"] == "Tickets"
    end

    return unless ticket_offer

    show.ticket_link = public_ticket_link(ticket_offer["url"])
    show.status = ticket_offer["status"]
  end

  # Bandsintown puts our API key in its ticket URLs (?app_id=...). Those
  # links are shown on the site, so drop the key and add our affiliate code.
  def self.public_ticket_link(url)
    uri = URI.parse(url)
    params = URI.decode_www_form(uri.query.to_s).reject do |key, _|
      key == "app_id" || key == "affil_code"
    end
    params << [ "affil_code", "blitzentrapper" ]
    uri.query = URI.encode_www_form(params)
    uri.to_s
  rescue URI::InvalidURIError
    url
  end

  def self.update_location_info(show, received_show)
    show.city = received_show["venue"]["city"]
    show.country = received_show["venue"]["country"]
    show.region = received_show["venue"]["region"]
    lat, lng = received_show["venue"].values_at("latitude", "longitude")
    # Bandsintown sends 0,0 for venues it can't place. Keep coordinates we
    # already have, or else look the venue up on OpenStreetMap.
    unless real_coordinates?(lat, lng)
      return if show.coordinates?

      lat, lng = VenueGeocoder.locate(venue: show.venue, city: show.city,
                                      region: show.region, country: show.country)
      return if lat.nil?
    end

    show.latitude = lat
    show.longitude = lng
  end

  # Great-circle distance in km.
  def self.distance_km(lat1, lng1, lat2, lng2)
    rad = Math::PI / 180
    a = Math.sin((lat2 - lat1) * rad / 2)**2 +
      Math.cos(lat1 * rad) * Math.cos(lat2 * rad) *
      Math.sin((lng2 - lng1) * rad / 2)**2
    6371 * 2 * Math.asin(Math.sqrt(a))
  end

  # 0,0 ("Null Island", off West Africa) means the venue was never placed.
  def self.real_coordinates?(lat, lng)
    return false if lat.blank? || lng.blank?

    !(lat.to_f.abs < 0.01 && lng.to_f.abs < 0.01)
  end

  def self.update_bandsintown_id(show, received_show)
    show.bit_id = received_show["id"]
  end

  def self.log_import_summary(bit_shows, saved_shows)
    message = "Grabbed #{bit_shows.length} shows from Bandsintown and " \
              "created #{saved_shows.length} new shows."
    logger.info message
    message
  end

  private_class_method :fetch_bandsintown_shows, :process_bandsintown_shows,
                       :save_imported_show,
                       :update_show_from_bandsintown, :log_import_summary
end
