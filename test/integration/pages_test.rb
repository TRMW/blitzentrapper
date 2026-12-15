# frozen_string_literal: true

require "test_helper"

class PagesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    User.create!(login: "Matt", email: "matt@example.com", password: "password123")
    User.create!(login: "regular", email: "regular@example.com", password: "password123")
  end

  def block(type, props = {})
    { "type" => type, "props" => { "id" => "#{type}-#{SecureRandom.hex(3)}" }.merge(props) }
  end

  def page_data(content, root = {})
    { "root" => { "props" => { "title" => "Test", "layout" => "panel", "showTitle" => true }.merge(root) }, "content" => content }
  end

  test "/home is the band site's home page until someone edits it" do
    Show.create!(date: Date.today + 10, venue: "Mississippi Studios", city: "Portland", region: "OR")
    get "/home"
    assert_response :success
    assert_select "main.pb-page--full .pb-section", 3
    assert_select ".pb-logo__image[src*='design/logo']"
    assert_select "a.pb-button--boxed[href='https://open.spotify.com/album/7z0CJIBil6dgvYnodD6G8W']", text: "NEW FULL LENGTH ALBUM OUT NOW!?!"
    assert_select ".pb-text a[href='https://ffm.to/100sof1000smillionsofbillions']", text: "Yep Roc"
    assert_select ".pb-video iframe[src='https://www.youtube-nocookie.com/embed/gdID2O35M8w']"
    assert_select "iframe.pb-player[src='https://open.spotify.com/embed/track/4Ks73actcqVURztJs04h9s']"
    assert_select ".pb-section[style*='design/background']"
    assert_select ".pb-show__venue", text: "Mississippi Studios"
  end

  test "/contact is the band site's contact page until someone edits it, and /about goes there" do
    get "/contact"
    assert_response :success
    assert_select "h1.pb-page__title", text: "Contact"
    assert_select ".pb-grid--gap-lines > .pb-box", 4
    assert_select ".pb-box h2", text: "Management"
    assert_select ".pb-box a[href='mailto:Peter@newfrontiertouring.com']"
    assert_select ".pb-box .pb-fit-cover img[src*='design/contact-logo']"
    get "/about"
    assert_redirected_to "/contact"
    get "/"
    assert_select ".site-nav__link[href='https://www.blitzentrapper.net/about-3']", text: "Contact"
  end

  test "only admins can use the page editor" do
    get "/admin/pages"
    assert_redirected_to "/"
    log_in("regular")
    get "/admin/pages/home/edit"
    assert_redirected_to "/"
    patch "/admin/pages/home", params: { data: page_data([]) }, as: :json
    assert_nil Page.find_by(slug: "home")
    post "/admin/pages", params: { page: { title: "Press" } }
    assert_equal 0, Page.count
    post "/admin/pages/home/preview", params: { data: page_data([]).to_json }
    assert_redirected_to "/"
  end

  test "the editor's preview shows unsaved changes as the full page" do
    log_in("Matt")
    get "/admin/pages/home/edit"
    settings = JSON.parse(css_select("#page-editor-settings").first.text)
    assert_equal "/admin/pages/home/preview", settings["previewUrl"]

    data = page_data([ block("Heading", "text" => "Not live yet", "level" => "h1") ], "layout" => "full")
    post "/admin/pages/home/preview", params: { data: data.to_json }
    assert_response :success
    assert_select "body.body--home-index"
    assert_select "h1.pb-heading", text: "Not live yet"
    assert_select ".site-nav"
    assert_select ".page-preview-banner"
    assert_equal "noindex", response.headers["X-Robots-Tag"]
    assert_nil Page.find_by(slug: "home")

    post "/admin/pages/contact/preview", params: { data: page_data([ block("Text", "text" => "<p>Draft</p>") ]).to_json }
    assert_select "body.body--home-contact"
    assert_select ".pb-page--panel .pb-text", text: "Draft"

    post "/admin/pages/home/preview", params: { data: "{nope" }
    assert_response :unprocessable_entity
    post "/admin/pages/home/preview", params: { data: { "content" => "x" }.to_json }
    assert_response :unprocessable_entity
  end

  test "an admin edits /home in the editor and publishes it" do
    log_in("Matt")
    get "/admin/pages"
    assert_select "a[href='/admin/pages/home/edit']"
    get "/admin/pages/home/edit"
    assert_response :success
    assert_select "#page-editor"
    settings = JSON.parse(css_select("#page-editor-settings").first.text)
    assert_equal "/admin/pages/home", settings["saveUrl"]
    assert_equal "full", settings.dig("data", "root", "props", "layout")
    assert_match "design/logo", settings.dig("metadata", "logoUrl")
    assert settings["builtinImages"].key?("feature.jpg")

    data = page_data([
      block("Heading", "text" => "On tour", "level" => "h1", "size" => "huge", "align" => "center", "color" => "#FF0000"),
      block("Columns", "layout" => "2-1", "column1" => [ block("Text", "text" => "<p>Hi <script>alert(1)</script><a href=\"javascript:x\">bad</a></p>") ],
                       "column2" => [ block("Button", "label" => "Tickets", "url" => "https://example.com/t", "style" => "nav") ]),
      block("Image", "src" => "javascript:alert(1)"),
      block("Nope", "text" => "unknown blocks are skipped")
    ], "layout" => "full")
    patch "/admin/pages/home", params: { data: data }, as: :json
    assert_response :success

    get "/home"
    assert_select "h1.pb-heading.pb-size-huge.pb-align-center[style='color: #ff0000']", text: "On tour"
    assert_select ".pb-columns--2-1 .pb-text a:not([href])", text: "bad"
    assert_select ".pb-text script", 0
    assert_select ".pb-text a[href^='javascript']", 0
    assert_select "a.pb-button--nav.site-nav__link[href='https://example.com/t']", text: "Tickets"
    assert_select ".pb-image", 0
    assert_no_match "unknown blocks", response.body

    delete "/admin/pages/home"
    assert_nil Page.find_by(slug: "home")
    get "/home"
    assert_select ".pb-video"
  end

  test "an admin adds a page at its own address" do
    log_in("Matt")
    post "/admin/pages", params: { page: { title: "Press Kit" } }
    assert_redirected_to "/admin/pages/press-kit/edit"
    patch "/admin/pages/press-kit", params: { data: page_data([ block("Text", "text" => "<p>Photos</p>") ], "title" => "Press Kit") }, as: :json
    assert_response :success

    get "/press-kit"
    assert_response :success
    assert_select "h1.pb-page__title", text: "Press Kit"
    assert_select "title", /Press Kit/

    post "/admin/pages", params: { page: { title: "Shows", slug: "shows" } }
    assert_response :unprocessable_entity
    assert_match "already used by the site", response.body
    post "/admin/pages", params: { page: { title: "x", slug: "Not OK!" } }
    assert_response :unprocessable_entity

    delete "/admin/pages/press-kit"
    get "/press-kit"
    assert_response :not_found
  end

  test "the editor's data must look like page data" do
    log_in("Matt")
    patch "/admin/pages/contact", params: { data: { "content" => "nope" } }, as: :json
    assert_response :unprocessable_entity
    assert_nil Page.find_by(slug: "contact")
  end

  test "images upload from the editor" do
    log_in("Matt")
    post "/admin/pages/uploads", params: { file: Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/Dice.png"), "image/png") }
    assert_response :success
    assert_match %r{\A/rails/active_storage/blobs/}, response.parsed_body["url"]

    post "/admin/pages/uploads", params: { file: Rack::Test::UploadedFile.new(Rails.root.join("Rakefile"), "text/plain") }
    assert_response :unprocessable_entity
  end

  test "the log says who published a page and what changed" do
    User.create!(login: "earleytrapper", email: "eric@example.com", password: "password123")
    log_in("earleytrapper")
    text = block("Text", "text" => "<p>Hi</p>")
    image = block("Image")
    payload = logged_payload { patch "/admin/pages/home", params: { data: page_data([ text, image ]) }, as: :json }
    assert_equal "earleytrapper", payload[:user]
    assert_equal "added Text, Image; removed Section x3; page settings", payload[:edit]

    edited = text.deep_merge("props" => { "text" => "<p>Hello</p>" })
    payload = logged_payload { patch "/admin/pages/home", params: { data: page_data([ image, edited ], "title" => "Home!") }, as: :json }
    assert_equal "edited Text; moved blocks; page settings", payload[:edit]

    payload = logged_payload { patch "/admin/pages/home", params: { data: page_data([ image, edited ], "title" => "Home!") }, as: :json }
    assert_equal "no changes", payload[:edit]
    payload = logged_payload { delete "/admin/pages/home" }
    assert_equal "put back the built-in page", payload[:edit]
  end

  private

    def log_in(login)
      delete "/user_session"
      post "/user_session", params: { user_session: { login: login, password: "password123" } }
    end
end
