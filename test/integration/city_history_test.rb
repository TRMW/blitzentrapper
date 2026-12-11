require "test_helper"

class CityHistoryTest < ActionDispatch::IntegrationTest
  def portland_show(venue, date, **attrs)
    Show.create!(city: "Portland", region: "OR", country: "United States", venue: venue, date: date,
                 latitude: 45.52, longitude: -122.66, **attrs)
  end

  test "show page lists earlier and later past shows in the same city, newest first" do
    show = portland_show("Doug Fir", Date.new(2015, 3, 1))
    older = portland_show("Mississippi Studios", Date.new(2009, 6, 1))
    newer = portland_show("Crystal Ballroom", Date.new(2022, 12, 30))
    Show.create!(city: " portland ", region: "OR", venue: "Revolution Hall", date: Date.new(2018, 1, 1),
                 latitude: 45.51, longitude: -122.65)
    portland_show("Future Hall", Date.today + 30)
    portland_show("Hidden Hall", Date.new(2016, 1, 1), visible: false)
    portland_show("Dupe Hall", Date.new(2016, 1, 2), festival_dupe: true)
    Show.create!(city: "Portland", region: "ME", venue: "State Theatre", date: Date.new(2019, 4, 4),
                 latitude: 43.66, longitude: -70.26)
    Show.create!(city: "Seattle", region: "WA", venue: "Neumos", date: Date.new(2015, 3, 2),
                 latitude: 47.61, longitude: -122.32)

    get show_path(show)

    assert_response :success
    assert_select ".city-history h2", text: "Past shows in Portland"
    venues = css_select(".city-history .shows-table__show__info__cell--venue a").map(&:text)
    assert_equal [ "Crystal Ballroom", "Revolution Hall", "Mississippi Studios" ], venues
    assert_select ".city-history a[href=?]", show_path(newer)
    assert_select ".city-history a[href=?]", show_path(older)
    assert_select ".city-history", text: /2009/
    assert_select ".city-history", text: /Portland, OR/, count: 0
  end

  test "show page has no city history when it's the only show there" do
    show = portland_show("Doug Fir", Date.new(2015, 3, 1))

    get show_path(show)

    assert_response :success
    assert_select ".city-history", count: 0
  end
end
