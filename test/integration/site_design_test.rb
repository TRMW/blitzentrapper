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

  test "/home shows the home page content" do
    get "/home"
    assert_response :success
    assert_select ".homepage__headline", text: SiteDesign::DEFAULTS[:home_headline]
    assert_select ".homepage__body a[href='https://ffm.to/100sof1000smillionsofbillions']", text: "Yep Roc"
    assert_select ".homepage__video iframe[src='https://www.youtube-nocookie.com/embed/gdID2O35M8w']"
    assert_select "iframe.homepage__embed[src='https://open.spotify.com/embed/track/4Ks73actcqVURztJs04h9s']"
  end

  test "/home lists upcoming shows" do
    Show.create!(date: Date.today + 10, venue: "Mississippi Studios", city: "Portland", region: "OR")
    get "/home"
    assert_select ".homepage__show-venue", text: "Mississippi Studios"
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

  test "an admin changes colors, fonts, nav links and home page text" do
    log_in("Matt")
    get "/admin/design"
    assert_response :success

    patch "/admin/design", params: { site_design: {
      accent_color: "#FF0000", heading_font: "Oswald", nav_links: "Tour | /shows\nNope | javascript:alert(1)",
      home_headline: "TOUR DATES ADDED", facebook_url: "", custom_css: "body { color: red } </style><script>x</script>"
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
    assert_select ".homepage__headline", text: "TOUR DATES ADDED"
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

  test "parts of /home left empty are rendered hidden, for the preview to fill in" do
    SiteDesign.create!(home_headline: "", home_video_url: "", feature_embed_url: "")
    get "/home"
    assert_select ".homepage__headline[hidden]"
    assert_select ".homepage__video[hidden] iframe:not([src])"
    assert_select "iframe.homepage__embed[hidden]:not([src])"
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
    patch "/admin/design", params: { site_design: { accent_color: "red; } body { x", home_video_url: "javascript:alert(1)",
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

  test "uploads must be images" do
    log_in("Matt")
    file = Rack::Test::UploadedFile.new(Rails.root.join("Rakefile"), "text/plain")
    patch "/admin/design", params: { site_design: { background_image: file } }
    assert_response :unprocessable_entity
    assert_match "must be a PNG, JPEG, GIF or WebP image", response.body
  end

  test "/contact shows the built-in contact tiles, and /about goes there" do
    get "/contact"
    assert_response :success
    assert_select "h1.contact__title", text: "Contact"
    assert_select ".contact-tile", 4
    assert_select ".contact-tile h2", text: "Management"
    assert_select ".contact-tile a[href='mailto:Peter@newfrontiertouring.com']"
    assert_select ".contact-tile img[src*='design/contact-logo']"
    get "/about"
    assert_redirected_to "/contact"
    get "/"
    assert_select ".site-nav__link[href='/contact']", text: "Contact"
  end

  test "an admin edits the contact page's tiles and layout" do
    log_in("Matt")
    get "/admin/design"
    assert_select "[data-preview-page='/contact']"

    patch "/admin/design", params: { site_design: {
      contact_title: "Get in touch", contact_columns: "3", contact_gap: "Small gap", contact_tiles_customized: "1",
      contact_tiles_attributes: {
        "0" => { kind: "text", heading: "Press", body: "Ask us", background_color: "#ABCDEF", text_align: "left", wide: "1", position: "1" },
        "1" => { kind: "image", default_image: "design/contact-peaches.jpg", image_fit: "contain", link_url: "/shows", position: "0" }
      }
    } }
    assert_redirected_to "/admin/design"
    design = SiteDesign.first
    assert_equal [ "image", "text" ], design.contact_tiles.map(&:kind)
    assert_equal "#abcdef", design.contact_tiles.last.background_color

    get "/contact"
    assert_select "h1.contact__title", text: "Get in touch"
    assert_select "style#site-design", /--contact-columns: 3;/
    assert_select ".contact-tile", 2
    assert_select ".contact-tile--wide h2", text: "Press"
    assert_select ".contact-tile a.contact-tile__link[href='/shows'] img[src*='design/contact-peaches']"

    tile = design.contact_tiles.last
    patch "/admin/design", params: { site_design: { contact_tiles_customized: "1",
      contact_tiles_attributes: { "0" => { id: tile.id, _destroy: "1" } } } }
    assert_equal 1, design.contact_tiles.reload.size
  end

  test "an admin can leave the contact page with no tiles" do
    log_in("Matt")
    patch "/admin/design", params: { site_design: { contact_tiles_customized: "1" } }
    get "/contact"
    assert_select ".contact-tile", 0
  end

  test "bad contact tiles are rejected" do
    log_in("Matt")
    patch "/admin/design", params: { site_design: { contact_tiles_customized: "1",
      contact_tiles_attributes: { "0" => { kind: "text", link_url: "javascript:alert(1)", background_color: "red" } } } }
    assert_response :unprocessable_entity
    assert_nil SiteDesign.first
  end

  private

    def log_in(login)
      delete "/user_session"
      post "/user_session", params: { user_session: { login: login, password: "password123" } }
    end
end
