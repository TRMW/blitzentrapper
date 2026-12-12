# frozen_string_literal: true

require "test_helper"

class ModerationMailerTest < ActionMailer::TestCase
  setup do
    @user = User.new(login: "williams25", email: "spam@example.com", url: "https://slope2.example.io")
    @user.reset_persistence_token
    @user.save!
    regular = User.new(login: "regular", email: "regular@example.com")
    regular.reset_persistence_token
    regular.save!
    @topic = Topic.create!(title: "November", posts_attributes: [ { body: "What's new?", user: regular } ])
    @post = @topic.posts.create!(
      user: @user,
      body: "<p>Play Slope 2 &amp; more at <a href=\"https://slope2.example.io/play\">slope2</a></p><p>Second line</p>"
    )
  end

  test "says who, where, why and links to the moderation page" do
    with_env("MODERATION_EMAIL" => "mod@example.com, other@example.com") do
      mail = ModerationMailer.post_held(@post)
      assert_equal [ "mod@example.com", "other@example.com" ], mail.to
      assert_equal "Held for moderation: williams25 on \"November\"", mail.subject

      body = mail.body.to_s
      assert_includes body, "http://localhost:3000/admin/moderation"
      assert_includes body, "http://localhost:3000/forum/november##{@post.id}"
      assert_includes body, "http://localhost:3000/users/williams25"
      assert_includes body, "Why it was held: #{@post.held_reason}"
      assert_includes body, "Play Slope 2 & more at slope2 (https://slope2.example.io/play)\n\nSecond line"
      assert_no_match "<p>", body
    end
  end

  test "names the show for a held show comment" do
    show = Show.create!(venue: "The Picador", city: "Iowa City", date: Date.new(2009, 7, 18))
    held = show.posts.create!(user: @user, body: "<p>see www.slope2.example.io</p>")
    assert held.held?
    with_env("MODERATION_EMAIL" => "mod@example.com") do
      mail = ModerationMailer.post_held(held)
      assert_equal "Held for moderation: williams25 on \"The Picador - 07/18/09\"", mail.subject
      assert_includes mail.body.to_s, "http://localhost:3000/shows/#{show.to_param}"
    end
  end

  test "is off until an address is set" do
    with_env("MODERATION_EMAIL" => nil) { assert_not ModerationMailer.enabled? }
    with_env("MODERATION_EMAIL" => " , ") { assert_not ModerationMailer.enabled? }
    with_env("MODERATION_EMAIL" => "mod@example.com") { assert ModerationMailer.enabled? }
  end

  private

  def with_env(values)
    saved = values.keys.index_with { |key| ENV[key] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    saved.each { |key, value| ENV[key] = value }
  end
end
