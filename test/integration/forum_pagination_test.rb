require "test_helper"

# The forum index pages topics with will_paginate. A single page renders no
# links at all, so this creates enough topics to get a second page.
class ForumPaginationTest < ActionDispatch::IntegrationTest
  setup do
    user = User.new(login: "fan", password: "secret123")
    user.reset_persistence_token
    user.save!(validate: false)

    21.times do |i|
      Topic.create!(title: "Topic #{i}", posts_attributes: [ { body: "Post #{i}", user: user } ])
    end
  end

  test "forum index links to the next page" do
    get "/"
    assert_response :success
    assert_select ".pagination a", text: "Next"

    get "/forum/page/2"
    assert_response :success
    assert_select ".pagination .previous_page", text: "Previous"
  end
end
