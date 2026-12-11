require "test_helper"
require "minitest/mock"

class VenueGeocoderTest < ActiveSupport::TestCase
  ALLSTON = [ 42.3539, -71.1337 ].freeze

  test "uses the venue when it's in the city" do
    results = { "Allston, MA, United States" => ALLSTON,
                "Great Scott, Allston, MA, United States" => [ 42.3501, -71.1306 ] }

    coords = with_results(results) { locate }

    assert_equal [ 42.3501, -71.1306 ], coords
  end

  test "falls back to the city when the venue match is somewhere else" do
    results = { "Allston, MA, United States" => ALLSTON,
                "Great Scott, Allston, MA, United States" => [ 51.5, -0.12 ] }

    assert_equal ALLSTON, with_results(results) { locate }
  end

  test "falls back to the city when the venue isn't found" do
    assert_equal ALLSTON, with_results("Allston, MA, United States" => ALLSTON) { locate }
  end

  test "returns nil when the city isn't found" do
    assert_nil with_results({}) { locate }
  end

  test "asks Nominatim with an identifying User-Agent and reads the first hit" do
    request = nil
    http = Object.new
    http.define_singleton_method(:get) do |path, headers|
      request = [ path, headers ]
      Net::HTTPOK.new("1.1", "200", "OK").tap do |response|
        response.instance_variable_set(:@read, true)
        response.instance_variable_set(:@body, [ { "lat" => "42.35", "lon" => "-71.13" } ].to_json)
      end
    end

    coords = Net::HTTP.stub(:start, ->(*_args, **_options, &block) { block.call(http) }) do
      VenueGeocoder.search("Great Scott, Allston")
    end

    assert_equal [ 42.35, -71.13 ], coords
    assert_match "q=Great+Scott%2C+Allston", request.first
    assert_match "BlitzenTrapperForum", request.last["User-Agent"]
  end

  test "returns nil when the request fails" do
    coords = Net::HTTP.stub(:start, ->(*) { raise Net::OpenTimeout }) do
      VenueGeocoder.search("Great Scott, Allston")
    end

    assert_nil coords
  end

  private

  def locate
    VenueGeocoder.locate(venue: "Great Scott", city: "Allston", region: "MA", country: "United States")
  end

  def with_results(results, &block)
    VenueGeocoder.stub(:search, ->(query) { results[query] }, &block)
  end
end
