# frozen_string_literal: true

require "test_helper"

class ModerationQueueTest < ActionDispatch::IntegrationTest
  SPAM = "<p>Play Slope 2 unblocked at <a href=\"https://slope2.example.io\">slope2</a></p>"

  setup do
    @regular = create_user("regular")
    @spammer = create_user("williams25")
    @admin = create_user("Matt")
    @topic = Topic.create!(title: "November", posts_attributes: [ { body: "What's new?", user: @regular } ])
  end

  test "a spammy first reply is held, hidden from others, and shown to its author" do
    log_in("williams25")
    post "/posts", params: { post: { body: SPAM, postable_id: @topic.id, postable_type: "Topic" } }
    held = Post.order(:id).last
    assert held.held?
    assert_match "unblocked", held.held_reason
    follow_redirect!
    assert_match "a moderator will check it", response.body
    assert_match "Waiting for a moderator", response.body

    log_in("regular")
    get "/forum/#{@topic.slug}"
    assert_no_match "slope2", response.body
    get "/posts.atom"
    assert_no_match "slope2", response.body
  end

  test "a held reply doesn't bump its topic" do
    before = @topic.reload.last_post_date
    log_in("williams25")
    post "/posts", params: { post: { body: SPAM, postable_id: @topic.id, postable_type: "Topic" } }
    assert_equal before, @topic.reload.last_post_date
  end

  test "a spammy new topic stays off the forum until approved" do
    log_in("williams25")
    post "/forum", params: { topic: { title: "Slope 2 unblocked", posts_attributes: { "0" => { body: SPAM } } } }
    topic = Topic.find_by!(title: "Slope 2 unblocked")
    assert topic.posts.first.held?

    log_in("regular")
    get "/forum"
    assert_no_match "Slope 2 unblocked", response.body
    get "/forum/#{topic.slug}"
    assert_response :not_found

    topic.posts.first.approve!
    get "/forum"
    assert_match "Slope 2 unblocked", response.body
  end

  test "admins approve held posts, and the author posts freely after that" do
    held = hold_post
    log_in("Matt")
    get "/admin/moderation"
    assert_match "williams25", response.body
    post "/admin/moderation/#{held.id}/approve"
    assert held.reload.visible?
    assert_nil held.held_reason
    assert_equal held.created_at.to_i, @topic.reload.last_post_date.to_i

    second = @topic.posts.create!(body: SPAM, user: @spammer)
    assert second.visible?
  end

  test "admins can reject a post and delete its author" do
    held = hold_post
    log_in("Matt")
    assert_difference -> { User.count }, -1 do
      post "/admin/moderation/#{held.id}/reject", params: { delete_user: 1 }
    end
    assert_not Post.exists?(held.id)
  end

  test "rejecting never deletes an author with approved posts" do
    held = hold_post
    @topic.posts.create!(body: "older real post", user: @spammer, visible: true)
    log_in("Matt")
    assert_no_difference -> { User.count } do
      post "/admin/moderation/#{held.id}/reject", params: { delete_user: 1 }
    end
    assert_not Post.exists?(held.id)
  end

  test "a held post emails the moderators" do
    with_moderation_email("mod@example.com") do
      log_in("williams25")
      assert_enqueued_emails 1 do
        post "/posts", params: { post: { body: SPAM, postable_id: @topic.id, postable_type: "Topic" } }
      end
      held = Post.order(:id).last
      assert_enqueued_email_with ModerationMailer, :post_held, args: [ held ]

      log_in("regular")
      assert_no_enqueued_emails do
        post "/posts", params: { post: { body: "Great show!", postable_id: @topic.id, postable_type: "Topic" } }
      end
    end
  end

  test "a held new topic emails the moderators too" do
    with_moderation_email("mod@example.com") do
      log_in("williams25")
      perform_enqueued_jobs do
        post "/forum", params: { topic: { title: "Slope 2 unblocked", posts_attributes: { "0" => { body: SPAM } } } }
      end
      mail = ActionMailer::Base.deliveries.last
      assert_equal [ "mod@example.com" ], mail.to
      assert_match "Slope 2 unblocked", mail.subject
    end
  end

  test "no email goes out when no moderation address is set" do
    with_moderation_email(nil) do
      assert_no_enqueued_emails { hold_post }
    end
  end

  test "non-admins can't see or act on the queue" do
    held = hold_post
    log_in("regular")
    get "/admin/moderation"
    assert_redirected_to "/"
    post "/admin/moderation/#{held.id}/approve"
    assert held.reload.held?
  end

  private

  def hold_post
    @topic.posts.create!(body: SPAM, user: @spammer).tap { |post| assert post.held? }
  end

  def with_moderation_email(address)
    saved = ENV["MODERATION_EMAIL"]
    ENV["MODERATION_EMAIL"] = address
    yield
  ensure
    ENV["MODERATION_EMAIL"] = saved
  end

  def create_user(login)
    User.create!(login: login, email: "#{login}@example.com", password: "password123")
  end

  def log_in(login)
    delete "/user_session"
    post "/user_session", params: { user_session: { login: login, password: "password123" } }
  end
end
