require "net/http"

# Reads a show's setlist from the setlist.fm API, for shows that have no
# setlist of our own.
#
# setlist.fm's API terms don't allow storing their data: only short-term
# caching, shown to visitors right after it's fetched, with a link back to
# setlist.fm. So nothing here is saved to the database; results live in
# Rails.cache for a few hours at most.
# https://www.setlist.fm/help/api-terms
#
# Needs SETLISTFM_API_KEY (a free key from https://www.setlist.fm/settings/api).
# Without it, every lookup returns nil.
class SetlistFm
  ARTIST_MBID = "a186c93d-0f30-4c56-9265-98c0eba19242".freeze # Blitzen Trapper
  SEARCH_URL = URI("https://api.setlist.fm/rest/1.0/search/setlists").freeze
  HTTP_OPTIONS = { use_ssl: true, open_timeout: 3, read_timeout: 5 }.freeze

  CACHE_TTL = 6.hours
  # A failed lookup is retried sooner than a successful one is refreshed.
  ERROR_TTL = 10.minutes
  # setlist.fm allows about 1,440 calls a day; leave headroom.
  DAILY_LIMIT = 1_000

  Song = Struct.new(:name, :info, :cover, :with, :tape, keyword_init: true)
  SetSection = Struct.new(:name, :encore, :songs, keyword_init: true)
  Setlist = Struct.new(:url, :venue, :sets, keyword_init: true) do
    def songs
      sets.flat_map(&:songs)
    end
  end

  def self.api_key
    ENV["SETLISTFM_API_KEY"].presence
  end

  def self.enabled?
    api_key.present?
  end

  # The setlist.fm setlist for the show, or nil when there isn't one (or the
  # API can't be reached).
  def self.setlist_for(show)
    return unless enabled? && show.date

    key = "setlistfm/v1/#{show.id}/#{show.date.iso8601}"
    cached = Rails.cache.read(key)
    return cached[:setlist] if cached

    setlist, ttl = lookup(show)
    Rails.cache.write(key, { setlist: setlist }, expires_in: ttl)
    setlist
  end

  # The shows, from those given, that have a setlist on setlist.fm. Looks
  # up whole years at a time (a few calls each, cached like single
  # setlists) so a page of shows doesn't make a call per show. A show
  # matches a setlist on its date; when several shows share that date
  # (festivals, SXSW), only the one at the setlist's venue does.
  def self.shows_with_setlists(shows)
    return [] unless enabled?

    shows.select(&:date).group_by { |show| show.date.year }.flat_map do |year, list|
      dates = setlist_dates(year)
      same_day = list.group_by(&:date)
      list.select do |show|
        venues = dates[show.date.iso8601]
        next false unless venues
        same_day[show.date].size == 1 || venues.include?(show.venue.to_s.downcase.squish)
      end
    end
  end

  # Dates (ISO 8601) in `year` that have a setlist with songs on
  # setlist.fm, each with its venues' names in lower case.
  def self.setlist_dates(year)
    key = "setlistfm/v1/year/#{year}"
    cached = Rails.cache.read(key)
    return cached[:dates] if cached

    dates, ttl = lookup_year(year)
    Rails.cache.write(key, { dates: dates }, expires_in: ttl)
    dates
  end

  # setlist.fm pages its search 20 setlists at a time; a busy year is 5 or so.
  MAX_YEAR_PAGES = 10
  # setlist.fm allows 2 calls a second.
  PAGE_GAP = 0.6

  def self.lookup_year(year)
    dates = {}
    (1..MAX_YEAR_PAGES).each do |page|
      return [ {}, ERROR_TTL ] unless within_daily_limit?

      sleep(PAGE_GAP) if page > 1 && !Rails.env.test?
      response = get(artistMbid: ARTIST_MBID, year: year, p: page)
      break if response.is_a?(Net::HTTPNotFound) # no (more) setlists
      unless response.is_a?(Net::HTTPSuccess)
        Rails.logger.warn "setlist.fm returned #{response.code} for #{year}, page #{page}"
        return [ {}, ERROR_TTL ]
      end

      body = JSON.parse(response.body)
      body.fetch("setlist", []).each do |data|
        next if parse(data).songs.empty?

        date = Date.strptime(data["eventDate"].to_s, "%d-%m-%Y").iso8601
        (dates[date] ||= []) << data.dig("venue", "name").to_s.downcase.squish
      rescue Date::Error
        next
      end
      break if page * body["itemsPerPage"].to_i >= body["total"].to_i
    end
    [ dates, CACHE_TTL ]
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError,
         OpenSSL::SSL::SSLError, JSON::ParserError => e
    Rails.logger.warn "setlist.fm lookup failed for #{year}: #{e.class}: #{e.message}"
    [ {}, ERROR_TTL ]
  end

  def self.lookup(show)
    return [ nil, ERROR_TTL ] unless within_daily_limit?

    response = get(artistMbid: ARTIST_MBID, date: show.date.strftime("%d-%m-%Y"))
    case response
    when Net::HTTPSuccess
      setlists = JSON.parse(response.body).fetch("setlist", []).map { |data| parse(data) }
      [ best_match(setlists, show), CACHE_TTL ]
    when Net::HTTPNotFound # setlist.fm answers 404 when nothing matches
      [ nil, CACHE_TTL ]
    else
      Rails.logger.warn "setlist.fm returned #{response.code} for show #{show.id}"
      [ nil, ERROR_TTL ]
    end
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError,
         OpenSSL::SSL::SSLError, JSON::ParserError => e
    Rails.logger.warn "setlist.fm lookup failed for show #{show.id}: #{e.class}: #{e.message}"
    [ nil, ERROR_TTL ]
  end

  def self.get(params)
    uri = SEARCH_URL.dup
    uri.query = params.to_query
    request = Net::HTTP::Get.new(uri)
    request["x-api-key"] = api_key
    request["Accept"] = "application/json"
    request["Accept-Language"] = "en"
    Net::HTTP.start(uri.host, uri.port, **HTTP_OPTIONS) { |http| http.request(request) }
  end

  # Counts calls per UTC day in the cache, so crawlers can't use up the
  # API quota.
  def self.within_daily_limit?
    key = "setlistfm/calls/#{Time.now.utc.to_date.iso8601}"
    calls = Rails.cache.increment(key, 1, expires_in: 1.day)
    calls.nil? || calls <= DAILY_LIMIT
  end

  def self.parse(data)
    sets = Array(data.dig("sets", "set")).map do |set|
      songs = Array(set["song"]).map do |song|
        Song.new(name: song["name"].to_s.squish, info: song["info"].presence,
                 cover: song.dig("cover", "name"), with: song.dig("with", "name"),
                 tape: song["tape"] == true)
      end
      SetSection.new(name: set["name"].presence, encore: set["encore"], songs: songs.select { |s| s.name.present? })
    end
    Setlist.new(url: data["url"], venue: data.dig("venue", "name"), sets: sets.select { |s| s.songs.any? })
  end

  # Festivals and SXSW can have more than one setlist on a date: prefer the
  # one at this show's venue, then the longest.
  def self.best_match(setlists, show)
    setlists = setlists.select { |s| s.songs.any? }
    venue = show.venue.to_s.downcase.squish
    setlists.max_by do |s|
      [ s.venue.to_s.downcase.squish == venue ? 1 : 0, s.songs.size ]
    end
  end

  private_class_method :lookup, :lookup_year, :get, :within_daily_limit?, :parse, :best_match
end
