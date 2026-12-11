require "test_helper"
require "minitest/mock"

class ShowSetlistfmTest < ActionDispatch::IntegrationTest
  setup do
    @show = Show.create!(city: "Portland", venue: "Crystal Ballroom", date: Date.new(2010, 5, 4))
    @previous_key = ENV["SETLISTFM_API_KEY"]
    ENV["SETLISTFM_API_KEY"] = "test-key"
    @setlist = SetlistFm::Setlist.new(
      url: "https://www.setlist.fm/setlist/blitzen-trapper/2010/crystal.html",
      venue: "Crystal Ballroom",
      sets: [
        SetlistFm::SetSection.new(songs: [
          SetlistFm::Song.new(name: "Black River Killer"),
          SetlistFm::Song.new(name: "Jolene", cover: "Dolly Parton")
        ]),
        SetlistFm::SetSection.new(encore: 1, songs: [ SetlistFm::Song.new(name: "Furr") ])
      ]
    )
  end

  teardown do
    ENV["SETLISTFM_API_KEY"] = @previous_key
  end

  test "a past show tells the setlist widget where to get the setlist.fm setlist" do
    get show_path(@show)
    assert_select "meta[name='blitzen-setlist-data-setlistfm-url'][content=?]", show_setlistfm_path(@show)
  end

  test "so does a show with its own setlist, to show both" do
    @show.setlistings.create!(song: Song.create!(title: "Furr"), position: 1)
    get show_path(@show)
    assert_select "meta[name='blitzen-setlist-data-setlistfm-url']"
  end

  test "upcoming shows don't" do
    @show.update!(date: Date.today + 30)
    get show_path(@show)
    assert_select "meta[name='blitzen-setlist-data-setlistfm-url']", count: 0
  end

  test "nothing is asked for without an API key" do
    ENV["SETLISTFM_API_KEY"] = nil
    get show_path(@show)
    assert_select "meta[name='blitzen-setlist-data-setlistfm-url']", count: 0
  end

  test "returns the setlist as JSON, with setlist.fm's link" do
    SetlistFm.stub(:setlist_for, @setlist) do
      get show_setlistfm_path(@show)
    end

    assert_response :success
    assert_equal "noindex", response.headers["X-Robots-Tag"]
    data = response.parsed_body
    assert_equal @setlist.url, data["url"]
    assert_equal [ "Black River Killer", "Jolene" ], data["sets"][0]["songs"].map { |song| song["name"] }
    assert_equal "Dolly Parton", data["sets"][0]["songs"][1]["cover"]
    assert_equal 1, data["sets"][1]["encore"]
  end

  test "answers 204 when setlist.fm has nothing" do
    SetlistFm.stub(:setlist_for, nil) do
      get show_setlistfm_path(@show)
    end
    assert_response :no_content
  end

  test "shows pages say where to ask about setlist.fm badges, and load the script" do
    get show_year_path(2010)
    assert_select "nav[data-setlistfm-year-url=?]", show_year_setlistfm_path("YEAR")
    assert_select "script[src*='setlistfm_badges']"
  end

  test "archive rows without our own setlist are marked for a setlist.fm check" do
    ours = Show.create!(city: "Seattle", venue: "Neumos", date: Date.new(2010, 6, 1))
    ours.setlistings.create!(song: Song.create!(title: "Furr"), position: 1)
    get show_year_path(2010)
    assert_select ".shows-table__show[data-show-id='#{@show.id}'][data-setlistfm-year='2010']"
    assert_select ".shows-table__show[data-show-id='#{ours.id}']:not([data-setlistfm-year])"
  end

  test "so are the past shows in the same city on a show page" do
    Show.create!(city: "Portland", venue: "Doug Fir", date: Date.new(2008, 3, 1))
    get show_path(@show)
    assert_select ".city-history .shows-table__show[data-setlistfm-year='2008']"
  end

  test "and search results, but not upcoming shows" do
    Show.create!(city: "Portland", venue: "Revolution Hall", date: Date.today + 30)
    post "/shows/search", params: { query: "Portland" }, xhr: true
    assert_select ".shows-table__show[data-setlistfm-year='2010']"
    assert_select ".shows-table__show[data-setlistfm-year]", count: 1
  end

  test "no setlist.fm badges without an API key" do
    ENV["SETLISTFM_API_KEY"] = nil
    get show_year_path(2010)
    assert_select "nav[data-setlistfm-year-url]", count: 0
    assert_select "script[src*='setlistfm_badges']", count: 0
  end

  test "lists the year's shows with a setlist.fm setlist but none of our own" do
    ours = Show.create!(city: "Seattle", venue: "Neumos", date: Date.new(2010, 6, 1))
    ours.setlistings.create!(song: Song.create!(title: "Furr"), position: 1)
    asked = nil
    lookup = lambda do |shows|
      asked = shows
      shows
    end

    SetlistFm.stub(:shows_with_setlists, lookup) { get show_year_setlistfm_path(2010) }

    assert_response :success
    assert_equal [ @show ], asked
    assert_equal({ "shows" => [ { "id" => @show.id, "url" => show_path(@show) } ] }, response.parsed_body)
  end
end
