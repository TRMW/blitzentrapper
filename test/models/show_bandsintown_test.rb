require "test_helper"
require "minitest/mock"

class ShowBandsintownTest < ActiveSupport::TestCase
  setup do
    @previous_app_id = ENV["BANDSINTOWN_APP_ID"]
    ENV["BANDSINTOWN_APP_ID"] = "secret-key"
  end

  teardown do
    ENV["BANDSINTOWN_APP_ID"] = @previous_app_id
  end

  test "imports new shows and updates existing ones" do
    existing = Show.create!(bit_id: 2, venue: "Old name", city: "Portland",
                            date: "2027-01-01")
    events = [ event(1, venue: "Crystal Ballroom"), event(2, venue: "Doug Fir") ]

    message = with_response(events) { Show.get_shows }

    assert_equal "Grabbed 2 shows from Bandsintown and created 1 new shows.", message
    show = Show.find_by!(bit_id: 1)
    assert_equal "Crystal Ballroom", show.venue
    assert_equal "Portland", show.city
    assert_equal "OR", show.region
    assert_equal Date.new(2027, 3, 1), show.date
    assert_in_delta 45.52, show.latitude.to_f
    assert_equal "https://www.bandsintown.com/t/1?came_from=267&affil_code=blitzentrapper",
                 show.ticket_link
    assert_equal "available", show.status
    assert_equal "Doug Fir", existing.reload.venue
  end

  test "keeps the API key out of ticket links" do
    with_response([ event(1) ]) { Show.get_shows }

    assert_not_includes Show.find_by!(bit_id: 1).ticket_link, "secret-key"
  end

  test "counts every new show, not just the first" do
    message = with_response([ event(1), event(2), event(3) ]) { Show.get_shows }

    assert_match "created 3 new shows", message
  end

  test "leaves manually edited shows alone" do
    manual = Show.create!(bit_id: 1, venue: "Hand edited", city: "Portland",
                          date: "2027-01-01", manual: true)

    with_response([ event(1) ]) { Show.get_shows }

    assert_equal "Hand edited", manual.reload.venue
  end

  test "skips an event that isn't valid and imports the rest" do
    message = with_response([ event(1, city: ""), event(2) ]) { Show.get_shows }

    assert_match "created 1 new shows", message
    assert_nil Show.find_by(bit_id: 1)
    assert Show.find_by(bit_id: 2)
  end

  test "keeps existing coordinates when Bandsintown sends 0,0" do
    show = Show.create!(bit_id: 1, venue: "Great Scott", city: "Allston", date: "2027-01-01",
                        latitude: 42.35, longitude: -71.13)
    unplaced = event(1).tap { |e| e["venue"].merge!("latitude" => "0.0", "longitude" => "0.0") }

    no_lookup = ->(**) { flunk "looked up a show that already had coordinates" }
    VenueGeocoder.stub(:locate, no_lookup) { with_response([ unplaced ]) { Show.get_shows } }

    assert_in_delta 42.35, show.reload.latitude.to_f
    assert_in_delta(-71.13, show.longitude.to_f)
  end

  test "looks up a new show's venue when Bandsintown sends 0,0" do
    unplaced = event(1, venue: "Great Scott", city: "Allston")
    unplaced["venue"].merge!("latitude" => "0.0", "longitude" => "0.0", "region" => "MA")
    asked = nil
    lookup = lambda do |**args|
      asked = args
      [ 42.3501, -71.1306 ]
    end

    VenueGeocoder.stub(:locate, lookup) { with_response([ unplaced ]) { Show.get_shows } }

    show = Show.find_by!(bit_id: 1)
    assert_equal({ venue: "Great Scott", city: "Allston", region: "MA", country: "United States" }, asked)
    assert_in_delta 42.3501, show.latitude.to_f
    assert_in_delta(-71.1306, show.longitude.to_f)
  end

  test "imports the show without coordinates when the lookup finds nothing" do
    unplaced = event(1).tap { |e| e["venue"].merge!("latitude" => "0", "longitude" => "0") }

    VenueGeocoder.stub(:locate, nil) { with_response([ unplaced ]) { Show.get_shows } }

    show = Show.find_by!(bit_id: 1)
    assert_nil show.latitude
    assert_not show.coordinates?
  end

  test "sends the API key and date to Bandsintown" do
    requested = nil
    opener = lambda do |url, **_options|
      requested = url
      StringIO.new("[]")
    end

    URI.stub(:open, opener) { Show.get_shows("past") }

    assert_equal "https://rest.bandsintown.com/artists/Blitzen%20Trapper/events" \
                 "?app_id=secret-key&date=past", requested
  end

  test "by default imports past shows as well as upcoming ones" do
    requested = []
    opener = lambda do |url, **_options|
      requested << url[/date=(\w+)/, 1]
      StringIO.new([ event(url.include?("past") ? 1 : 2), event(3) ].to_json)
    end

    message = URI.stub(:open, opener) { Show.get_shows }

    assert_equal %w[upcoming past], requested
    assert_equal "Grabbed 3 shows from Bandsintown and created 3 new shows.", message
  end

  test "raises a clear error when the API key is missing" do
    ENV.delete("BANDSINTOWN_APP_ID")

    error = assert_raises(Show::BandsintownNotConfigured) { Show.get_shows }
    assert_match "BANDSINTOWN_APP_ID", error.message
  end

  private

  def with_response(events, &block)
    URI.stub(:open, ->(*_args, **_options) { StringIO.new(events.to_json) }, &block)
  end

  def event(id, venue: "Venue #{id}", city: "Portland")
    {
      "id" => id.to_s,
      "datetime" => "2027-03-01T20:00:00",
      "venue" => {
        "name" => venue, "city" => city, "region" => "OR",
        "country" => "United States", "latitude" => "45.52",
        "longitude" => "-122.68"
      },
      "offers" => [
        { "type" => "Tickets", "status" => "available",
          "url" => "https://www.bandsintown.com/t/#{id}?app_id=secret-key&came_from=267&" }
      ]
    }
  end
end
