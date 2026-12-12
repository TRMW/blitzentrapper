require "net/http"

# Reads Blitzen Trapper's live recordings from the Internet Archive.
#
# The band went trade friendly in 2009 and has a collection on the Archive,
# BlitzenTrapper, mostly Live Music Archive (etree) uploads by tapers. Their
# metadata is free to store, unlike setlist.fm's, so ArchiveRecording keeps a
# copy and show pages never wait on the Archive.
#
# Every item comes back as a hash with symbol keys: identifier, title,
# recorded_on (a Date or nil), venue, coverage, source, lineage, taper,
# collection and updated_at (a Time or nil). A track is a hash with string
# keys: file, title and length (whole seconds, or nil).
class InternetArchive
  class Error < StandardError; end

  COLLECTION = "BlitzenTrapper".freeze
  SEARCH_URL = URI("https://archive.org/advancedsearch.php").freeze
  FIELDS = %w[identifier title date venue coverage source lineage taper
              collection oai_updatedate].freeze
  # About 110 items today; one page covers years of new uploads.
  ROWS = 1_000
  HTTP_OPTIONS = { use_ssl: true, open_timeout: 5, read_timeout: 30 }.freeze

  # Archive identifiers are letters, digits, dots, dashes and underscores.
  IDENTIFIER = /\A[A-Za-z0-9][A-Za-z0-9._-]{0,99}\z/
  ITEM_URL = %r{\Ahttps?://(?:www\.)?archive\.org/(?:details|embed|download)/([^/?#]+)}

  # Every item in the band's collection.
  def self.collection_items
    query = [ [ "q", "collection:#{COLLECTION}" ], [ "rows", ROWS ], [ "output", "json" ] ] +
            FIELDS.map { |field| [ "fl[]", field ] }
    uri = SEARCH_URL.dup
    uri.query = URI.encode_www_form(query)
    body = get_json(uri)
    body.dig("response", "docs").to_a.map { |doc| normalize(doc) }
  end

  # One item, by identifier, from the metadata API. nil when it doesn't exist.
  def self.item(identifier)
    body = metadata(identifier)
    return nil if body["metadata"].blank?

    normalize(body["metadata"].merge("oai_updatedate" => body["item_last_updated"]))
  end

  # The item's tracks as MP3s, in order, which the Archive makes from every
  # audio upload. Empty when it has none.
  def self.tracks(identifier)
    tracks_from(metadata(identifier)["files"])
  end

  # Prefer the variable-bitrate MP3s; older items only have fixed-rate ones.
  MP3_FORMATS = [ "VBR MP3", "128Kbps MP3", "64Kbps MP3", "MP3" ].freeze

  def self.tracks_from(files)
    files = Array(files).select { |file| file.is_a?(Hash) && file["name"].to_s.downcase.end_with?(".mp3") }
    format = MP3_FORMATS.find { |f| files.any? { |file| file["format"] == f } }
    files = files.select { |file| file["format"] == format } if format
    files.sort_by { |file| [ file["track"].to_s[/\d+/].to_i.nonzero? || Float::INFINITY, file["name"] ] }.map do |file|
      {
        "file" => file["name"],
        "title" => text(file["title"]) || File.basename(file["name"], ".*"),
        "length" => parse_length(file["length"])
      }
    end
  end

  # The identifier in an archive.org details or embed link, or a bare
  # identifier. nil for anything else.
  def self.identifier_from(text)
    identifier = text.to_s.strip[ITEM_URL, 1]
    return if identifier.nil?

    identifier = URI.decode_www_form_component(identifier)
    identifier if identifier.match?(IDENTIFIER)
  rescue ArgumentError
    nil
  end

  def self.metadata(identifier)
    raise Error, "#{identifier.inspect} isn't an Internet Archive identifier" unless identifier.to_s.match?(IDENTIFIER)

    get_json(URI("https://archive.org/metadata/#{identifier}"))
  end

  def self.get_json(uri)
    response = Net::HTTP.start(uri.host, uri.port, **HTTP_OPTIONS) do |http|
      http.request(Net::HTTP::Get.new(uri, "Accept" => "application/json"))
    end
    raise Error, "The Internet Archive returned #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError,
         OpenSSL::SSL::SSLError, JSON::ParserError => e
    raise Error, "Couldn't reach the Internet Archive (#{e.class}: #{e.message})"
  end

  def self.normalize(doc)
    {
      identifier: doc["identifier"].to_s,
      title: text(doc["title"]),
      recorded_on: parse_date(doc["date"]),
      venue: text(doc["venue"]),
      coverage: text(doc["coverage"]),
      source: text(doc["source"]),
      lineage: text(doc["lineage"]),
      taper: text(doc["taper"]),
      collection: Array(doc["collection"]).join(", ").presence,
      updated_at: parse_time(doc["oai_updatedate"])
    }
  end

  # Most fields are strings, but uploaders can repeat any of them.
  def self.text(value)
    Array(value).map(&:to_s).map(&:squish).compact_blank.join("; ").presence
  end

  def self.parse_date(value)
    Date.iso8601(Array(value).first.to_s[0, 10])
  rescue Date::Error
    nil
  end

  # Seconds ("362.15") or minutes and seconds ("06:02").
  def self.parse_length(value)
    value = value.to_s.strip
    return nil if value.empty?

    seconds = value.split(":").map { |part| Float(part) }.reduce(0) { |total, part| total * 60 + part }
    seconds.round
  rescue ArgumentError
    nil
  end

  # oai_updatedate is a list of timestamps; the metadata API gives seconds.
  def self.parse_time(value)
    times = Array(value).filter_map do |v|
      v.is_a?(Numeric) ? Time.zone.at(v) : Time.zone.parse(v.to_s)
    rescue ArgumentError
      nil
    end
    times.max
  end

  private_class_method :metadata, :tracks_from, :get_json, :normalize, :text, :parse_date, :parse_time, :parse_length
end
