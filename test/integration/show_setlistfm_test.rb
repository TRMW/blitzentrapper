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
end
