require "test_helper"

class ShowYearPagerTest < ActionDispatch::IntegrationTest
  test "archive year links to the previous and next years" do
    get show_year_path(2015)

    assert_response :success
    assert_select ".year-pager__prev[href=?]", show_year_path(2014), text: "← 2014"
    assert_select ".year-pager__next[href=?]", show_year_path(2016), text: "2016 →"
  end

  test "first archive year has no previous link" do
    get show_year_path(2007)

    assert_select ".year-pager__prev", count: 0
    assert_select ".year-pager__next[href=?]", show_year_path(2008)
  end

  test "latest archive year has no next link" do
    latest = Show.archive_starting_year
    get show_year_path(latest)

    assert_select ".year-pager__prev[href=?]", show_year_path(latest - 1)
    assert_select ".year-pager__next", count: 0
  end

  test "upcoming shows page links to past shows" do
    Show.create!(city: "Portland", region: "OR", venue: "Doug Fir", date: Date.today + 30)

    get shows_path

    assert_select ".year-pager a[href=?]", archive_index_path, text: "Browse past shows →"
  end
end
