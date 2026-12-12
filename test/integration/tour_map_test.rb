require "test_helper"

class TourMapTest < ActionDispatch::IntegrationTest
  test "archive year lists its shows with coordinates on the map, in date order" do
    later = Show.create!(city: "Paris", country: "France", venue: "La Cigale", date: Date.new(2024, 5, 4),
                         latitude: 48.88, longitude: 2.34)
    earlier = Show.create!(city: "London", country: "United Kingdom", venue: "Scala", date: Date.new(2024, 5, 2),
                           latitude: 51.53, longitude: -0.12)
    Show.create!(city: "Nowhere", region: "OR", venue: "No Coords Hall", date: Date.new(2024, 5, 3))
    Show.create!(city: "Allston", region: "MA", venue: "Null Island Club", date: Date.new(2024, 5, 3),
                 latitude: 0, longitude: 0)
    Show.create!(city: "Hidden", venue: "Hidden Club", date: Date.new(2024, 5, 5), latitude: 1, longitude: 1, visible: false)

    get show_year_path(2024)

    assert_response :success
    assert_select "script[src*=tour_map]"
    map = css_select(".tour-map").first
    stops = JSON.parse(map["data-stops"])
    assert_equal [ "Scala", "La Cigale" ], stops.map { |stop| stop["venue"] }
    assert_equal({ "lat" => 51.53, "lng" => -0.12, "venue" => "Scala", "place" => "London, United Kingdom",
                   "date" => "May 2, 2024", "start" => "2024-05-02", "end" => nil, "setlist" => false, "recording" => false, "comments" => 0,
                   "url" => show_path(earlier) }, stops.first)
    assert_equal show_path(later), stops.last["url"]
  end

  test "flags shows that have a setlist" do
    show = Show.create!(city: "Paris", country: "France", venue: "La Cigale", date: Date.new(2024, 5, 4),
                        latitude: 48.88, longitude: 2.34)
    show.setlistings.create!(song: Song.create!(title: "Furr"), position: 1)

    get show_year_path(2024)

    stops = JSON.parse(css_select(".tour-map").first["data-stops"])
    assert_equal true, stops.first["setlist"]
  end

  test "counts visible comments for the hover card and pluralizes the listing callout" do
    user = User.new(login: "fan", password: "secret123")
    user.reset_persistence_token
    user.save!(validate: false)
    show = Show.create!(city: "Paris", country: "France", venue: "La Cigale", date: Date.new(2024, 5, 4),
                        latitude: 48.88, longitude: 2.34)
    show.posts.create!(body: "Great show", user: user)
    show.posts.create!(body: "Spam", user: user, visible: false)

    get show_year_path(2024)

    stops = JSON.parse(css_select(".tour-map").first["data-stops"])
    assert_equal 1, stops.first["comments"]
    assert_select ".shows-table .callout", text: "1 comment!"
  end

  test "upcoming shows page has a map of the upcoming shows" do
    Show.create!(city: "Portland", region: "OR", country: "United States", venue: "Doug Fir", date: Date.today + 30,
                 latitude: 45.52, longitude: -122.66)
    Show.create!(city: "Paris", country: "France", venue: "La Cigale", date: Date.today - 30, latitude: 48.88, longitude: 2.34)

    get shows_path

    assert_response :success
    stops = JSON.parse(css_select(".tour-map").first["data-stops"])
    assert_equal [ "Doug Fir" ], stops.map { |stop| stop["venue"] }
  end

  test "no map when no show that year has coordinates" do
    Show.create!(city: "Nowhere", region: "OR", venue: "No Coords Hall", date: Date.new(2023, 5, 3))

    get show_year_path(2023)

    assert_response :success
    assert_select ".tour-map", 0
    assert_select "script[src*=tour_map]", 0
  end
end
