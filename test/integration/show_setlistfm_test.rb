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

  test "a past show without a setlist asks for the setlist.fm one" do
    get show_path(@show)
    assert_select "[data-setlistfm-url=?]", show_setlistfm_path(@show)
  end

  test "a show with its own setlist doesn't" do
    @show.setlistings.create!(song: Song.create!(title: "Furr"), position: 1)
    get show_path(@show)
    assert_select "[data-setlistfm-url]", count: 0
  end

  test "nothing is asked for without an API key" do
    ENV["SETLISTFM_API_KEY"] = nil
    get show_path(@show)
    assert_select "[data-setlistfm-url]", count: 0
  end

  test "renders the setlist with a followable link back to setlist.fm" do
    SetlistFm.stub(:setlist_for, @setlist) do
      get show_setlistfm_path(@show)
    end

    assert_response :success
    assert_equal "noindex", response.headers["X-Robots-Tag"]
    assert_select ".setlist__track__display-title", count: 3
    assert_select ".setlist__track__note", text: "(Dolly Parton cover)"
    assert_select ".setlist__encore-display", text: "Encore"
    link = css_select("a[href='#{@setlist.url}']").first
    assert link, "needs the attribution link"
    assert_nil link["rel"]
    assert_no_match "page-view", response.body
  end

  test "answers 204 when setlist.fm has nothing" do
    SetlistFm.stub(:setlist_for, nil) do
      get show_setlistfm_path(@show)
    end
    assert_response :no_content
  end
end
