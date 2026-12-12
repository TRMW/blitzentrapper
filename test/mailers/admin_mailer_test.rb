# frozen_string_literal: true

require "test_helper"

class AdminMailerTest < ActionMailer::TestCase
  setup do
    @user = create_user("williams25", url: "https://slope2.example.io")
    @regular = create_user("regular")
    @topic = Topic.create!(title: "November", posts_attributes: [ { body: "What's new?", user: @regular } ])
    @post = @topic.posts.create!(
      user: @user,
      body: "<p>Play Slope 2 &amp; more at <a href=\"https://slope2.example.io/play\">slope2</a></p><p>Second line</p>"
    )
  end

  test "a held post says who, where, why and links to the moderation page" do
    with_env("ADMIN_EMAIL" => "mod@example.com, other@example.com") do
      mail = AdminMailer.post_held(@post)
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

  test "a held show comment names the show" do
    show = Show.create!(venue: "The Picador", city: "Iowa City", date: Date.new(2009, 7, 18))
    held = show.posts.create!(user: @user, body: "<p>see www.slope2.example.io</p>")
    assert held.held?
    with_env("ADMIN_EMAIL" => "mod@example.com") do
      mail = AdminMailer.post_held(held)
      assert_equal "Held for moderation: williams25 on \"The Picador - 07/18/09\"", mail.subject
      assert_includes mail.body.to_s, "http://localhost:3000/shows/#{show.to_param}"
    end
  end

  test "a new reply links to the post" do
    reply = @topic.posts.create!(user: @regular, body: "<p>Can't wait</p>")
    with_env("ADMIN_EMAIL" => "mod@example.com") do
      mail = AdminMailer.post_published(reply)
      assert_equal "New post from regular on \"November\"", mail.subject
      assert_includes mail.body.to_s, "regular posted on November."
      assert_includes mail.body.to_s, "http://localhost:3000/forum/november##{reply.id}"
      assert_includes mail.body.to_s, "Can't wait"
    end
  end

  test "a setlist lists the songs with the encore, and what it replaced" do
    show = Show.create!(venue: "Crystal Ballroom", city: "Portland", date: Date.new(2024, 5, 4), encore: 2)
    [ "Furr", "Black River Killer", "Wild Mountain Nation" ].each_with_index do |title, i|
      show.setlistings.create!(position: i + 1, song: Song.create!(title: title))
    end
    with_env("ADMIN_EMAIL" => "mod@example.com") do
      mail = AdminMailer.setlist_entered(show, @regular, [ "Furr" ])
      assert_equal "Setlist changed from regular: Crystal Ballroom, Portland (May 4, 2024)", mail.subject
      body = mail.body.to_s
      assert_includes body, "regular changed the setlist for Crystal Ballroom, Portland (May 4, 2024)."
      assert_includes body, "http://localhost:3000/shows/#{show.to_param}"
      assert_includes body, "1. Furr\n2. Black River Killer\nEncore:\n3. Wild Mountain Nation\n"
      assert_includes body, "Before:\n1. Furr"

      first = AdminMailer.setlist_entered(show, @regular, [])
      assert_match(/\ANew setlist from regular/, first.subject)
      assert_no_match "Before:", first.body.to_s
    end
  end

  test "is off until an address is set, and knows the admins' own addresses" do
    with_env("ADMIN_EMAIL" => nil) { assert_not AdminMailer.enabled? }
    with_env("ADMIN_EMAIL" => " , ") { assert_not AdminMailer.enabled? }
    with_env("ADMIN_EMAIL" => "regular@EXAMPLE.com") do
      assert AdminMailer.enabled?
      assert AdminMailer.recipient?(@regular)
      assert_not AdminMailer.recipient?(@user)
    end
  end

  private

  def create_user(login, attrs = {})
    user = User.new(attrs.merge(login: login, email: "#{login}@example.com"))
    user.reset_persistence_token
    user.save!
    user
  end

  def with_env(values)
    saved = values.keys.index_with { |key| ENV[key] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    saved.each { |key, value| ENV[key] = value }
  end
end
