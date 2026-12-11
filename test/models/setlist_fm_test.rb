require "test_helper"
require "minitest/mock"

class SetlistFmTest < ActiveSupport::TestCase
  # Stands in for Net::HTTP: records requests and returns a canned response.
  class FakeHTTP
    attr_reader :requests

    def initialize(response)
      @response = response
      @requests = []
    end

    def request(req)
      @requests << req
      @response
    end
  end

  SETLISTS = {
    "setlist" => [
      {
        "url" => "https://www.setlist.fm/setlist/blitzen-trapper/2010/other.html",
        "venue" => { "name" => "Some Festival Stage" },
        "sets" => { "set" => [ { "song" => [ { "name" => "Furr" } ] } ] }
      },
      {
        "url" => "https://www.setlist.fm/setlist/blitzen-trapper/2010/crystal.html",
        "venue" => { "name" => "Crystal Ballroom" },
        "sets" => { "set" => [
          { "song" => [
            { "name" => "Intro", "tape" => true },
            { "name" => "Black River Killer" },
            { "name" => "Jolene", "cover" => { "name" => "Dolly Parton" } }
          ] },
          { "encore" => 1, "song" => [ { "name" => "Furr", "info" => "acoustic" } ] }
        ] }
      }
    ]
  }.freeze

  setup do
    @show = Show.create!(city: "Portland", venue: "Crystal Ballroom", date: Date.new(2010, 5, 4))
    @previous_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    @previous_key = ENV["SETLISTFM_API_KEY"]
    ENV["SETLISTFM_API_KEY"] = "test-key"
  end

  teardown do
    Rails.cache = @previous_cache
    ENV["SETLISTFM_API_KEY"] = @previous_key
  end

  def ok_response(body)
    response = Net::HTTPOK.new("1.1", "200", "OK")
    response.instance_variable_set(:@read, true)
    response.instance_variable_set(:@body, body.to_json)
    response
  end

  def with_http(response, &block)
    fake = FakeHTTP.new(response)
    Net::HTTP.stub(:start, ->(*_args, **_opts, &blk) { blk.call(fake) }) { block.call(fake) }
    fake
  end

  test "returns nil without an API key, without calling the API" do
    ENV["SETLISTFM_API_KEY"] = nil
    fake = with_http(ok_response(SETLISTS)) { assert_nil SetlistFm.setlist_for(@show) }
    assert_empty fake.requests
  end

  test "searches by artist and date and prefers the setlist at the show's venue" do
    setlist = nil
    fake = with_http(ok_response(SETLISTS)) { setlist = SetlistFm.setlist_for(@show) }

    request = fake.requests.first
    assert_equal "test-key", request["x-api-key"]
    assert_equal "application/json", request["Accept"]
    query = Rack::Utils.parse_query(request.uri.query)
    assert_equal "04-05-2010", query["date"]
    assert_equal SetlistFm::ARTIST_MBID, query["artistMbid"]

    assert_equal "https://www.setlist.fm/setlist/blitzen-trapper/2010/crystal.html", setlist.url
    assert_equal [ "Intro", "Black River Killer", "Jolene", "Furr" ], setlist.songs.map(&:name)
    assert setlist.songs.first.tape
    assert_equal "Dolly Parton", setlist.songs[2].cover
    assert_equal 1, setlist.sets.last.encore
  end

  test "caches the result instead of calling again" do
    fake = with_http(ok_response(SETLISTS)) do
      2.times { SetlistFm.setlist_for(@show) }
    end
    assert_equal 1, fake.requests.size
  end

  test "a 404 means no setlist, and is cached too" do
    not_found = Net::HTTPNotFound.new("1.1", "404", "Not Found")
    fake = with_http(not_found) do
      2.times { assert_nil SetlistFm.setlist_for(@show) }
    end
    assert_equal 1, fake.requests.size
  end

  test "setlists without songs don't count" do
    empty = { "setlist" => [ { "url" => "x", "venue" => { "name" => "Crystal Ballroom" }, "sets" => { "set" => [] } } ] }
    with_http(ok_response(empty)) { assert_nil SetlistFm.setlist_for(@show) }
  end

  test "a timeout returns nil" do
    Net::HTTP.stub(:start, ->(*_args, **_opts) { raise Net::ReadTimeout }) do
      assert_nil SetlistFm.setlist_for(@show)
    end
  end

  test "stops calling the API after the daily limit" do
    Rails.cache.write("setlistfm/calls/#{Time.now.utc.to_date.iso8601}", SetlistFm::DAILY_LIMIT, raw: true)
    fake = with_http(ok_response(SETLISTS)) { assert_nil SetlistFm.setlist_for(@show) }
    assert_empty fake.requests
  end

  # Stands in for Net::HTTP across several calls, one response per call.
  class SequenceHTTP
    attr_reader :requests

    def initialize(responses)
      @responses = responses
      @requests = []
    end

    def request(req)
      @requests << req
      @responses.shift || raise("unexpected request")
    end
  end

  def year_setlist(date, venue, songs: [ "Furr" ])
    {
      "eventDate" => date, "url" => "https://www.setlist.fm/x",
      "venue" => { "name" => venue },
      "sets" => { "set" => songs.any? ? [ { "song" => songs.map { |name| { "name" => name } } } ] : [] }
    }
  end

  def with_http_sequence(responses, &block)
    fake = SequenceHTTP.new(responses)
    Net::HTTP.stub(:start, ->(*_args, **_opts, &blk) { blk.call(fake) }) { block.call(fake) }
    fake
  end

  test "finds a year's shows with setlists, a page of the year at a time" do
    page1 = { "itemsPerPage" => 2, "total" => 3, "setlist" => [
      year_setlist("04-05-2010", "Crystal Ballroom"),
      year_setlist("05-05-2010", "Doug Fir", songs: [])
    ] }
    page2 = { "itemsPerPage" => 2, "total" => 3, "setlist" => [ year_setlist("13-03-2010", "Mohawk") ] }
    no_songs = Show.create!(city: "Portland", venue: "Doug Fir", date: Date.new(2010, 5, 5))
    sxsw = Show.create!(city: "Austin", venue: "Mohawk", date: Date.new(2010, 3, 13))
    other_sxsw = Show.create!(city: "Austin", venue: "Emo's", date: Date.new(2010, 3, 13))
    none = Show.create!(city: "Seattle", venue: "Neumos", date: Date.new(2010, 6, 1))

    found = nil
    fake = with_http_sequence([ ok_response(page1), ok_response(page2) ]) do
      found = SetlistFm.shows_with_setlists([ @show, no_songs, sxsw, other_sxsw, none ])
    end

    assert_equal [ @show, sxsw ], found
    assert_equal [ "1", "2" ], fake.requests.map { |r| Rack::Utils.parse_query(r.uri.query)["p"] }
    assert_equal "2010", Rack::Utils.parse_query(fake.requests.first.uri.query)["year"]
  end

  test "caches a year's lookup" do
    body = { "itemsPerPage" => 20, "total" => 1, "setlist" => [ year_setlist("04-05-2010", "Crystal Ballroom") ] }
    fake = with_http_sequence([ ok_response(body) ]) do
      2.times { assert_equal [ @show ], SetlistFm.shows_with_setlists([ @show ]) }
    end
    assert_equal 1, fake.requests.size
  end

  test "a year with no setlists is a 404" do
    not_found = Net::HTTPNotFound.new("1.1", "404", "Not Found")
    with_http_sequence([ not_found ]) { assert_empty SetlistFm.shows_with_setlists([ @show ]) }
  end

  test "finds nothing without an API key" do
    ENV["SETLISTFM_API_KEY"] = nil
    fake = with_http_sequence([]) { assert_empty SetlistFm.shows_with_setlists([ @show ]) }
    assert_empty fake.requests
  end
end
