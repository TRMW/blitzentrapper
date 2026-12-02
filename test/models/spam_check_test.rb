# frozen_string_literal: true

require "test_helper"

class SpamCheckTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(login: "newbie", email: "newbie@example.com", password: "password123")
    @topic = Topic.create!(title: "Tour dates", posts_attributes: [ { body: "Who's going?", user: User.create!(login: "regular", email: "r@example.com", password: "password123") } ])
  end

  test "a plain first post isn't held" do
    assert_empty reasons("Saw them in Portland last night, what a show!")
  end

  test "a first post with an outside link is held" do
    assert_includes reasons("<p>Try <a href=\"https://slope2.example.io\">this</a></p>").join, "post links to https://slope2.example.io"
  end

  test "video embeds and band links are fine" do
    assert_empty reasons("<iframe src=\"https://www.youtube.com/embed/abc\"></iframe> see https://www.blitzentrapper.net/shows")
  end

  test "spam words in the post are caught" do
    assert_includes reasons("Play Slope 2 unblocked, the best online game").join, "unblocked"
  end

  test "spam words in a new topic's title are caught" do
    topic = Topic.new(title: "Best casino bonuses")
    post = Post.new(body: "hello", user: @user, postable: topic)
    assert_includes SpamCheck.reasons_to_hold(post).join, "casino"
  end

  test "a profile website or spammy profile is caught" do
    @user.update!(url: "cheap-pills.example.com", interests: "SEO and backlinks")
    found = reasons("Hi all").join(" | ")
    assert_includes found, "profile website cheap-pills.example.com"
    assert_includes found, "profile interests mentions seo, backlinks"
  end

  test "words inside other words don't count" do
    assert_empty reasons("I bet the setlist was better than the seoul show")
  end

  test "only first posts are checked" do
    @topic.posts.create!(body: "Hello!", user: @user)
    assert_empty reasons("Here's my band https://example.com")
  end

  private

  def reasons(body)
    SpamCheck.reasons_to_hold(Post.new(body: body, user: @user, postable: @topic))
  end
end
