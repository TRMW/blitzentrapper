# frozen_string_literal: true

require "test_helper"

class SiteDesignTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    User.create!(login: "Matt", email: "matt@example.com", password: "password123")
    User.create!(login: "regular", email: "regular@example.com", password: "password123")
  end

  test "pages use the built-in design before anyone changes it" do
    get "/"
    assert_response :success
    assert_select "style#site-design", /--accent-color: #fff86b;/
    assert_select ".site-nav__link", text: "Merchandise"
    assert_select "a.site-nav__social-link[aria-label=Instagram]"
    assert_select "img.header__logo[src*='design/logo']"
  end

  test "admin pages show the header without the logo" do
    log_in("Matt")
    get "/admin/shows"
    assert_response :success
    assert_select "header.header .site-nav"
    assert_select "img.header__logo", 0
    get "/admin/traffic"
    assert_select "img.header__logo", 0
    get "/"
    assert_select "img.header__logo"
    get "/shows/admin"
    assert_redirected_to "/admin/shows"
  end

  test "only Matt sees the shows, traffic and moderation links" do
    User.create!(login: "earley", email: "eric@example.com", password: "password123")
    log_in("earley")
    get "/"
    assert_select ".userbar__actions a[href='/admin/design']"
    assert_select ".userbar__actions a[href='/admin/pages']"
    assert_select ".userbar__actions a[href='/admin/shows']", 0
    assert_select ".userbar__actions a[href='/admin/traffic']", 0
    assert_select ".userbar__actions a[href='/admin/moderation']", 0
    log_in("Matt")
    get "/"
    assert_select ".userbar__actions a[href='/admin/shows']"
    assert_select ".userbar__actions a[href='/admin/traffic']"
    assert_select ".userbar__actions a[href='/admin/moderation']"
  end

  test "only admins can open the design page" do
    get "/admin/design"
    assert_redirected_to "/"
    log_in("regular")
    get "/admin/design"
    assert_redirected_to "/"
    patch "/admin/design", params: { site_design: { accent_color: "#ff0000" } }
    assert_nil SiteDesign.first
  end

  test "an admin changes colors, fonts and nav links" do
    log_in("Matt")
    get "/admin/design"
    assert_response :success

    patch "/admin/design", params: { site_design: {
      accent_color: "#FF0000", heading_font: "Oswald", nav_links: "Tour | /shows\nNope | javascript:alert(1)",
      facebook_url: "", custom_css: "body { color: red } </style><script>x</script>"
    } }
    assert_redirected_to "/admin/design"
    design = SiteDesign.first
    assert_equal "#ff0000", design.accent_color
    assert_nil design.text_color, "a setting left at its default stays blank"

    get "/home"
    assert_select "style#site-design", /--accent-color: #ff0000;/
    assert_select "style#site-design", /--heading-font: Oswald/
    assert_select "link[href*='fonts.googleapis.com'][href*='Oswald']"
    assert_select ".site-nav__link", count: 1, text: "Tour"
    assert_select "a.site-nav__social-link[aria-label=Facebook][hidden]"
    assert_no_match "</style><script>", response.body
  end

  test "the design page has a live preview of the site" do
    log_in("Matt")
    get "/admin/design"
    assert_select "iframe[data-design-preview-frame][src='/home']"
    assert_select ".userbar"
    assert_select "header.header", 0, "the design page shows just the admin bar and the form"
    assert_select "footer.footer", 0
    assert_select "form[data-design-preview-config]" do |form|
      config = JSON.parse(form.first["data-design-preview-config"])
      assert_equal "Poppins, sans-serif", config.dig("fonts", "Poppins", "stack")
      assert_match "design/logo", config.dig("images", "logo", "default")
    end
  end

  test "an admin styles buttons and links" do
    get "/"
    assert_select "style#site-design", /--button-radius: 6px;/
    assert_select "style#site-design", /--nav-button-radius: 999px;/
    assert_select "style#site-design", /--link-decoration: underline;/

    log_in("Matt")
    patch "/admin/design", params: { site_design: {
      button_color: "#d6336c", content_link_color: "#0057e1", button_shape: "Pill", nav_button_shape: "Square",
      link_underline: "On hover"
    } }
    assert_redirected_to "/admin/design"
    get "/"
    css = css_select("style#site-design").first.text
    assert_match "--button-color: #d6336c;", css
    assert_match "--content-link-color: #0057e1;", css
    assert_match "--button-radius: 999px;", css
    assert_match "--nav-button-radius: 0;", css
    assert_match "--link-decoration: none; --link-hover-decoration: underline;", css
  end

  test "an admin styles the top nav" do
    log_in("Matt")
    get "/admin/design"
    assert_select "fieldset legend", text: "Top nav"
    assert_select "select#site_design_nav_style option", text: "Plain links"

    patch "/admin/design", params: { site_design: {
      nav_style: "Plain links", nav_size: "Large", nav_text_case: "UPPERCASE", nav_alignment: "Centered (icons above)",
      nav_hover_color: "#ffffff"
    } }
    assert_redirected_to "/admin/design"
    get "/"
    css = css_select("style#site-design").first.text
    assert_match "--nav-hover-color: #ffffff;", css
    assert_match "--nav-link-background: transparent;", css
    assert_match "--nav-link-hover-decoration: underline;", css
    assert_match "--nav-font-size: 18px;", css
    assert_match "--nav-text-transform: uppercase;", css
    assert_match "--nav-direction: column;", css
  end

  test "bad colors and links are rejected" do
    log_in("Matt")
    patch "/admin/design", params: { site_design: { accent_color: "red; } body { x", instagram_url: "javascript:alert(1)",
                                                    button_shape: "Blob" } }
    assert_response :unprocessable_entity
    assert_match "Button shape is not included in the list", response.body
    assert_match "must be a hex color", response.body
    assert_match "must start with http", response.body
    assert_nil SiteDesign.first
  end

  test "an admin uploads a logo, then goes back to the built-in one, then resets everything" do
    log_in("Matt")
    logo = Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/Dice.png"), "image/png")
    patch "/admin/design", params: { site_design: { logo: logo } }
    assert SiteDesign.first.logo.attached?
    get "/"
    assert_select "img.header__logo[src*='/rails/active_storage/']"

    patch "/admin/design", params: { site_design: { accent_color: "#fff86b" }, remove_images: [ "logo" ] }
    perform_enqueued_jobs
    assert_not SiteDesign.first.reload.logo.attached?

    patch "/admin/design", params: { site_design: { accent_color: "#123456" } }
    delete "/admin/design"
    assert_nil SiteDesign.first
  end

  test "the log says who saved the design and what changed" do
    User.create!(login: "E. Earley", email: "eric@example.com", password: "password123")
    log_in("E. Earley")
    logo = Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/Dice.png"), "image/png")
    payload = logged_payload { patch "/admin/design", params: { site_design: { accent_color: "#123456", logo: logo } } }
    assert_equal "E. Earley", payload[:user]
    assert_equal "accent_color, logo", payload[:edit]

    payload = logged_payload { patch "/admin/design", params: { site_design: { accent_color: "#123456" }, remove_images: [ "logo" ] } }
    assert_equal "logo removed", payload[:edit]
    payload = logged_payload { delete "/admin/design" }
    assert_equal "reset to the defaults", payload[:edit]
  end

  test "uploads must be images" do
    log_in("Matt")
    file = Rack::Test::UploadedFile.new(Rails.root.join("Rakefile"), "text/plain")
    patch "/admin/design", params: { site_design: { background_image: file } }
    assert_response :unprocessable_entity
    assert_match "must be a PNG, JPEG, GIF or WebP image", response.body
  end

  private

    def log_in(login)
      delete "/user_session"
      post "/user_session", params: { user_session: { login: login, password: "password123" } }
    end
end
