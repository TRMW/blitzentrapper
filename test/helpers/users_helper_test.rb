# frozen_string_literal: true

require "test_helper"

# Avatars carry width and height attributes so the page doesn't shift when
# they load.
class UsersHelperTest < ActionView::TestCase
  include ActiveJob::TestHelper

  setup do
    @user = User.new(login: "longtime fan", password: "secret123")
    @user.reset_persistence_token
    @user.save!(validate: false)
  end

  def attach_avatar(width:, height:)
    @user.avatar.attach(io: StringIO.new("image"), filename: "avatar.png", content_type: "image/png")
    @user.avatar.blob.update!(metadata: { analyzed: true, identified: true, width: width, height: height })
  end

  def image_attributes(html)
    img = Nokogiri::HTML5.fragment(html).at_css("img")
    [ img["width"], img["height"] ]
  end

  test "a landscape avatar is sized to fit the 115px box" do
    attach_avatar(width: 400, height: 300)
    assert_equal [ "115", "86" ], image_attributes(avatar_image(@user, :default))
  end

  test "a portrait avatar is sized to fit the 115px box" do
    attach_avatar(width: 300, height: 600)
    assert_equal [ "58", "115" ], image_attributes(avatar_image(@user, :default))
  end

  test "a small avatar is enlarged to the box, as ImageMagick does" do
    attach_avatar(width: 50, height: 50)
    assert_equal [ "115", "115" ], image_attributes(avatar_image(@user, :default))
  end

  test "a tiny avatar is sized to the 30px variant" do
    attach_avatar(width: 400, height: 300)
    assert_equal [ "30", "23" ], image_attributes(avatar_image(@user, :tiny))
  end

  test "the default avatar has its own size" do
    assert_equal [ "115", "105" ], image_attributes(avatar_image(@user, :default))
    assert_equal [ "115", "105" ], image_attributes(avatar_image(User.new))
  end

  test "an avatar that hasn't been analyzed has no size and is queued for analysis" do
    @user.avatar.attach(io: StringIO.new("image"), filename: "avatar.png", content_type: "image/png")
    @user.avatar.blob.update!(metadata: {})

    assert_enqueued_with(job: ActiveStorage::AnalyzeJob) do
      assert_equal [ nil, nil ], image_attributes(avatar_image(@user, :default))
    end
  end

  test "a former Facebook user without an upload gets the default avatar, not Facebook's silhouette" do
    @user.update_column(:fbid, "10209903100361636")
    html = avatar_image(@user, :default)
    assert_no_match "graph.facebook.com", html
    assert_equal [ "115", "105" ], image_attributes(html)
  end

  test "a former Facebook user's uploaded or imported avatar is shown" do
    @user.update_column(:fbid, "10209903100361636")
    attach_avatar(width: 200, height: 200)
    assert_equal [ "115", "115" ], image_attributes(avatar_image(@user, :default))
  end
end
