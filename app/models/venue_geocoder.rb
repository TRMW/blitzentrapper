# Looks up a show's coordinates on OpenStreetMap's free Nominatim search,
# for venues Bandsintown can't place (it sends 0,0 for those).
#
# Nominatim's usage policy allows one request a second with an identifying
# User-Agent, which is plenty for the odd unplaced venue in a nightly sync.
class VenueGeocoder
  SEARCH_URL = URI("https://nominatim.openstreetmap.org/search").freeze
  USER_AGENT = "BlitzenTrapperForum/1.0 (+https://forum.blitzentrapper.net)".freeze
  # A venue match further than this from the city is a different place
  # with the same name, so the city center is used instead.
  MAX_VENUE_KM = 50
  REQUEST_GAP = 1.1

  # Returns [ latitude, longitude ] for the venue, or for the city when the
  # venue can't be found, or nil.
  def self.locate(venue:, city:, region: nil, country: nil)
    place = [ city, region, country ].compact_blank.join(", ")
    return if city.blank?

    city_coords = search(place)
    return if city_coords.nil?

    venue_coords = venue.present? ? search("#{venue}, #{place}") : nil
    return city_coords if venue_coords.nil?
    return city_coords if Show.distance_km(*city_coords, *venue_coords) > MAX_VENUE_KM

    venue_coords
  end

  def self.search(query)
    pause
    uri = SEARCH_URL.dup
    uri.query = { q: query, format: "jsonv2", limit: 1 }.to_query
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 10) do |http|
      http.get(uri.request_uri, "User-Agent" => USER_AGENT)
    end
    return unless response.is_a?(Net::HTTPSuccess)

    hit = JSON.parse(response.body).first
    hit && [ hit["lat"].to_f, hit["lon"].to_f ]
  rescue StandardError => e
    Rails.logger.warn("Geocoding #{query.inspect} failed: #{e.class}: #{e.message}")
    nil
  end

  def self.pause
    sleep(REQUEST_GAP) unless Rails.env.test?
  end
end
