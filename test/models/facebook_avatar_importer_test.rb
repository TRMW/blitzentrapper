# frozen_string_literal: true

require "test_helper"

class FacebookAvatarImporterTest < ActiveSupport::TestCase
  CDN_URL = "https://scontent-iad3-1.xx.fbcdn.net/v/t1/photo.jpg"

  setup do
    @user = create_user("fb fan", fbid: "10209903100361636")
  end

  def create_user(login, **attributes)
    user = User.new(login: login, password: "secret123", **attributes)
    user.reset_persistence_token
    user.save!(validate: false)
    user
  end

  def http_response(klass, body, content_type)
    klass.new("1.1", "200", "OK").tap do |response|
      response["content-type"] = content_type
      response.instance_variable_set(:@read, true)
      response.instance_variable_set(:@body, body)
    end
  end

  def picture_json(silhouette: false, url: CDN_URL)
    { data: { is_silhouette: silhouette, url: url, width: 400, height: 400 } }.to_json
  end

  # Stubs Facebook: the Graph picture lookup answers with graph_body and the
  # CDN with a JPEG. Records the requested URIs.
  def run_importer(graph_body, dry_run: false, graph_class: Net::HTTPOK)
    requests = []
    importer = FacebookAvatarImporter.new(access_token: "123|abc", dry_run: dry_run, logger: Logger.new(nil))
    fake_get = lambda do |uri|
      requests << uri
      if uri.host == "graph.facebook.com"
        http_response(graph_class, graph_body, "application/json")
      else
        http_response(Net::HTTPOK, "jpeg bytes", "image/jpeg")
      end
    end
    result = importer.stub(:get, fake_get) { importer.run }
    [ result, requests ]
  end

  test "imports a real profile picture as the user's avatar, with the access token" do
    result, requests = run_importer(picture_json)

    assert_equal [ @user ], result.imported
    assert @user.reload.avatar.attached?
    assert_equal "jpeg bytes", @user.avatar.download
    assert_includes requests.first.query, "access_token=123%7Cabc"
    assert_equal CDN_URL, requests.last.to_s
  end

  test "a dry run saves nothing and doesn't download" do
    result, requests = run_importer(picture_json, dry_run: true)

    assert_equal [ @user ], result.imported
    assert_not @user.reload.avatar.attached?
    assert_equal 1, requests.size
  end

  test "skips silhouettes" do
    result, = run_importer(picture_json(silhouette: true))

    assert_equal [ @user ], result.silhouette
    assert_not @user.reload.avatar.attached?
  end

  test "counts Graph errors and non-Facebook image hosts as failures" do
    result, = run_importer("{}", graph_class: Net::HTTPBadRequest)
    assert_equal [ @user ], result.failed

    result, = run_importer(picture_json(url: "https://evil.example/x.jpg"))
    assert_equal [ @user ], result.failed
    assert_not @user.reload.avatar.attached?
  end

  test "only users with a Facebook id and no avatar are candidates" do
    create_user("password fan")
    with_avatar = create_user("fb fan with photo", fbid: "42")
    with_avatar.avatar.attach(io: StringIO.new("image"), filename: "a.png", content_type: "image/png")

    assert_equal [ @user ], FacebookAvatarImporter.candidates.to_a
  end
end
