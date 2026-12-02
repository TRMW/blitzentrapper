# frozen_string_literal: true

require "test_helper"

class ForumPostingTest < ActionDispatch::IntegrationTest
  setup do
    @author = create_user("author")
    @other = create_user("other")
    @topic = Topic.create!(title: "Tour dates", posts_attributes: [ { body: "Who's going?", user: @author } ])
    @post = @topic.posts.first
  end

  test "a visitor who isn't logged in can't post, even naming a user" do
    assert_no_difference -> { Post.count } do
      post "/posts", params: { post: { body: "spam", user_id: @author.id, postable_id: @topic.id, postable_type: "Topic" } }
    end
    assert_redirected_to "/user_session/new"
  end

  test "a visitor who isn't logged in can't start a topic" do
    assert_no_difference -> { Topic.count } do
      post "/forum", params: { topic: { title: "Spam", posts_attributes: { "0" => { body: "spam", user_id: @author.id } } } }
    end
    assert_redirected_to "/user_session/new"
  end

  test "a logged-in user's post is always their own" do
    log_in("other")
    assert_difference -> { Post.count }, 1 do
      post "/posts", params: { post: { body: "Me!", user_id: @author.id, postable_id: @topic.id, postable_type: "Topic" } }
    end
    assert_equal @other, Post.order(:id).last.user
  end

  test "posts can only go on topics and shows" do
    log_in("other")
    assert_no_difference -> { Post.count } do
      post "/posts", params: { post: { body: "Hi", postable_id: @other.id, postable_type: "User" } }
    end
    assert_response :bad_request
  end

  test "a logged-in user's new topic is always their own" do
    log_in("other")
    assert_difference -> { Topic.count }, 1 do
      post "/forum", params: { topic: { title: "New one", posts_attributes: { "0" => { body: "Hi", user_id: @author.id } } } }
    end
    assert_equal @other, Topic.find_by!(title: "New one").posts.first.user
  end

  test "users can't edit or delete someone else's post" do
    log_in("other")
    patch "/posts/#{@post.id}", params: { post: { body: "defaced" } }
    assert_equal "Who's going?", @post.reload.body

    assert_no_difference -> { Post.count } do
      delete "/posts/#{@post.id}"
    end
  end

  test "authors can edit their own post" do
    log_in("author")
    patch "/posts/#{@post.id}", params: { post: { body: "Edited" } }
    assert_equal "Edited", @post.reload.body
  end

  test "only admins can change or delete a topic" do
    log_in("author")
    assert_no_difference -> { Topic.count } do
      delete "/forum/#{@topic.id}"
    end
    patch "/forum/#{@topic.id}", params: { topic: { title: "Renamed" } }
    assert_equal "Tour dates", @topic.reload.title
  end

  private

  def create_user(login)
    User.create!(login: login, email: "#{login}@example.com", password: "password123")
  end

  def log_in(login)
    post "/user_session", params: { user_session: { login: login, password: "password123" } }
  end
end
