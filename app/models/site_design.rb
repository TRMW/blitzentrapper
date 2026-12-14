# The site's look, editable by admins at /admin/design: colors, fonts, the
# header (logo, nav links, social links), the page background, the /home
# page's content, and extra CSS.
#
# There's one row. A NULL column falls back to DEFAULTS, and a missing
# image to the matching file in app/assets/images/design, so the site looks
# like the band's main (Wix) site at www.blitzentrapper.net until someone
# changes it.
class SiteDesign < ActiveRecord::Base
  HEX_COLOR = /\A#\h{6}\z/

  COLORS = {
    background_color: "Page background (behind the background image)",
    header_color: "Header",
    header_text_color: "Header text",
    panel_color: "Content panel",
    text_color: "Text",
    link_color: "Links on the home page"
  }.freeze

  BUTTON_COLORS = {
    button_color: "Buttons",
    button_text_color: "Button text",
    content_link_color: "Links"
  }.freeze

  # accent_color and accent_text_color are the nav buttons' colors (they
  # were named before the nav had settings of its own).
  NAV_COLORS = {
    accent_color: "Button color",
    accent_text_color: "Text color",
    nav_hover_color: "Hover color"
  }.freeze

  ALL_COLORS = NAV_COLORS.merge(COLORS).merge(BUTTON_COLORS).freeze

  SHAPES = { "Rounded" => "6px", "Pill" => "999px", "Square" => "0" }.freeze

  # Settings picked from a list, shown in the design form's :group section.
  # Each option sets these CSS custom properties.
  STYLE_CHOICES = {
    nav_style: {
      group: :nav, label: "Style",
      options: {
        "Filled buttons" => {
          "nav-link-background" => "var(--accent-color)", "nav-link-color" => "var(--accent-text-color)",
          "nav-link-border" => "transparent", "nav-link-hover-background" => "var(--nav-hover-color)",
          "nav-link-hover-color" => "var(--accent-text-color)", "nav-link-hover-decoration" => "none",
          "nav-link-hover-shadow" => "0 3px 10px rgba(0, 0, 0, 0.3)"
        },
        "Outlined buttons" => {
          "nav-link-background" => "transparent", "nav-link-color" => "var(--accent-color)",
          "nav-link-border" => "var(--accent-color)", "nav-link-hover-background" => "var(--nav-hover-color)",
          "nav-link-hover-color" => "var(--accent-text-color)", "nav-link-hover-decoration" => "none",
          "nav-link-hover-shadow" => "0 3px 10px rgba(0, 0, 0, 0.3)"
        },
        "Plain links" => {
          "nav-link-background" => "transparent", "nav-link-color" => "var(--accent-color)",
          "nav-link-border" => "transparent", "nav-link-hover-background" => "transparent",
          "nav-link-hover-color" => "var(--nav-hover-color)", "nav-link-hover-decoration" => "underline",
          "nav-link-hover-shadow" => "none"
        }
      }
    },
    nav_button_shape: {
      group: :nav, label: "Shape",
      options: SHAPES.transform_values { |radius| { "nav-button-radius" => radius } }
    },
    nav_size: {
      group: :nav, label: "Size",
      options: {
        "Small" => { "nav-font-size" => "13px", "nav-padding" => "6px 11px" },
        "Medium" => { "nav-font-size" => "15px", "nav-padding" => "8px 14px" },
        "Large" => { "nav-font-size" => "18px", "nav-padding" => "10px 18px" }
      }
    },
    nav_text_case: {
      group: :nav, label: "Text case",
      options: {
        "As typed" => { "nav-text-transform" => "none" },
        "UPPERCASE" => { "nav-text-transform" => "uppercase" },
        "lowercase" => { "nav-text-transform" => "lowercase" }
      }
    },
    nav_font_weight: {
      group: :nav, label: "Weight",
      options: { "Regular" => { "nav-font-weight" => "400" }, "Bold" => { "nav-font-weight" => "600" } }
    },
    nav_alignment: {
      group: :nav, label: "Position",
      options: {
        "Right (icons left)" => { "nav-direction" => "row", "nav-justify" => "flex-end" },
        "Left (icons right)" => { "nav-direction" => "row-reverse", "nav-justify" => "flex-start" },
        "Centered (icons above)" => { "nav-direction" => "column", "nav-justify" => "center" }
      }
    },
    contact_columns: {
      group: :contact, label: "Columns",
      options: { "1" => { "contact-columns" => "1" }, "2" => { "contact-columns" => "2" }, "3" => { "contact-columns" => "3" } }
    },
    contact_gap: {
      group: :contact, label: "Between tiles",
      options: {
        "Thin lines" => { "contact-gap" => "1px", "contact-gap-color" => "#333333" },
        "Nothing" => { "contact-gap" => "0", "contact-gap-color" => "transparent" },
        "Small gap" => { "contact-gap" => "10px", "contact-gap-color" => "transparent" },
        "Large gap" => { "contact-gap" => "24px", "contact-gap-color" => "transparent" }
      }
    },
    contact_tile_height: {
      group: :contact, label: "Tile height",
      options: {
        "Fit the content" => { "contact-tile-height" => "0" },
        "Short" => { "contact-tile-height" => "240px" },
        "Medium" => { "contact-tile-height" => "400px" },
        "Tall" => { "contact-tile-height" => "560px" }
      }
    },
    button_shape: {
      group: :buttons, label: "Button shape",
      options: SHAPES.transform_values { |radius| { "button-radius" => radius } }
    },
    link_underline: {
      group: :buttons, label: "Underline links",
      options: {
        "Always" => { "link-decoration" => "underline", "link-hover-decoration" => "underline" },
        "On hover" => { "link-decoration" => "none", "link-hover-decoration" => "underline" },
        "Never" => { "link-decoration" => "none", "link-hover-decoration" => "none" }
      }
    }
  }.freeze

  # Fonts admins can pick. `google` is the Google Fonts family spec to load,
  # nil for fonts every computer has.
  FONTS = {
    "Helvetica" => { stack: "'Helvetica Neue', Helvetica, Arial, sans-serif" },
    "Arial" => { stack: "Arial, Helvetica, sans-serif" },
    "Georgia" => { stack: "Georgia, 'Times New Roman', serif" },
    "Poppins" => { stack: "Poppins, sans-serif", google: "Poppins:ital,wght@0,400;0,600;1,400;1,600" },
    "Cormorant Garamond" => { stack: "'Cormorant Garamond', Georgia, serif",
                              google: "Cormorant+Garamond:ital,wght@0,300;0,600;1,300;1,600" },
    "Raleway" => { stack: "Raleway, sans-serif", google: "Raleway:ital,wght@0,400;0,600;1,400" },
    "Playfair Display" => { stack: "'Playfair Display', Georgia, serif",
                            google: "Playfair+Display:ital,wght@0,400;0,700;1,400" },
    "Oswald" => { stack: "Oswald, Arial, sans-serif", google: "Oswald:wght@400;600" },
    "Space Mono" => { stack: "'Space Mono', monospace", google: "Space+Mono:ital,wght@0,400;0,700;1,400" },
    "Special Elite" => { stack: "'Special Elite', 'Courier New', monospace", google: "Special+Elite" }
  }.freeze

  FONT_FIELDS = {
    heading_font: "Headings",
    body_font: "Body text",
    nav_font: "Nav font"
  }.freeze

  DEFAULTS = {
    accent_color: "#fff86b",
    accent_text_color: "#242323",
    background_color: "#2a2f5c",
    header_color: "#1d2546",
    header_text_color: "#ffffff",
    panel_color: "#ffffff",
    text_color: "#242323",
    link_color: "#0057e1",
    button_color: "#242323",
    button_text_color: "#ffffff",
    content_link_color: "#242323",
    button_shape: "Rounded",
    nav_button_shape: "Pill",
    nav_hover_color: "#fff86b",
    nav_style: "Filled buttons",
    nav_size: "Medium",
    nav_text_case: "As typed",
    nav_font_weight: "Bold",
    nav_alignment: "Right (icons left)",
    contact_title: "Contact",
    contact_columns: "2",
    contact_gap: "Thin lines",
    contact_tile_height: "Medium",
    link_underline: "Always",
    heading_font: "Cormorant Garamond",
    body_font: "Helvetica",
    nav_font: "Poppins",
    nav_links: <<~LINKS.strip,
      Home | /home
      Contact | /contact
      Merchandise | https://store.blitzentrapper.net/
      Shows | /shows
      Eric's Substack | https://ericeearley.substack.com/
      BT Forum | /
    LINKS
    instagram_url: "https://instagram.com/blitzentrapper",
    facebook_url: "https://www.facebook.com/blitzentrapper",
    home_headline: "NEW FULL LENGTH ALBUM OUT NOW!?!",
    home_headline_url: "https://open.spotify.com/album/7z0CJIBil6dgvYnodD6G8W",
    home_body: <<~HTML.strip,
      New Album out on all platforms! You can stream the latest single “Planetarium” now, watch the video below...

      CD, standard black and 2nd edition turquoise vinyl are available now on @Bandcamp and the <a href="https://ffm.to/100sof1000smillionsofbillions">Yep Roc</a> store.
    HTML
    home_video_url: "https://www.youtube.com/watch?v=gdID2O35M8w",
    feature_heading: "New Full Length Album=>=>",
    feature_body: <<~TEXT.strip,
      <strong>Planetarium:</strong>
      "A love song at heart, it tracks my journey through therapy and beyond. Growing comfortable with impermanence and emptiness, the endless flow that surrounds us..."
    TEXT
    feature_url: "https://ffm.to/100sof1000smillionsofbillions",
    feature_embed_url: "https://open.spotify.com/track/4Ks73actcqVURztJs04h9s",
    custom_css: ""
  }.freeze

  # Uploadable images and the built-in file each falls back to.
  IMAGES = {
    logo: [ "Logo", "design/logo.png" ],
    background_image: [ "Page background", "design/background.jpg" ],
    home_image: [ "Home page top background", "design/background.jpg" ],
    feature_image: [ "Home page feature image (e.g. album cover)", "design/feature.jpg" ],
    feature_background_image: [ "Home page feature background", "design/feature-background.jpg" ]
  }.freeze
  IMAGE_TYPES = %w[image/png image/jpeg image/gif image/webp].freeze
  MAX_IMAGE_SIZE = 10.megabytes

  # The band site's Contact page (www.blitzentrapper.net/about-3), shown on
  # /contact until an admin saves tiles of their own.
  DEFAULT_CONTACT_TILES = [
    { kind: "image", default_image: "design/contact-logo.jpg", background_color: "#e8e6e6", image_fit: "cover" },
    { kind: "text", heading: "Management", background_color: "#a3d9f6", text_color: "#0057e1", text_align: "center",
      body: "Brady Brock\n<a href=\"mailto:bradyandrewbrock@gmail.com\">bradyandrewbrock@gmail.com</a>" },
    { kind: "text", heading: "Booking", background_color: "#a3d9f6", text_color: "#0057e1", text_align: "center",
      body: "Peter Loomis,\nNew Frontier\n615-321-6152\n<a href=\"mailto:Peter@newfrontiertouring.com\">Peter@newfrontiertouring.com</a>" },
    { kind: "image", default_image: "design/contact-peaches.jpg", background_color: "#e8e6e6", image_fit: "cover" }
  ].freeze

  IMAGES.each_key { |name| has_one_attached name }

  has_many :contact_tiles, -> { order(:position, :id) }, dependent: :destroy, inverse_of: :site_design
  accepts_nested_attributes_for :contact_tiles, allow_destroy: true

  validates(*ALL_COLORS.keys, format: { with: HEX_COLOR, message: "must be a hex color like #ff8800" }, allow_blank: true)
  validates(*FONT_FIELDS.keys, inclusion: { in: FONTS.keys }, allow_blank: true)
  STYLE_CHOICES.each do |field, choice|
    validates field, inclusion: { in: choice[:options].keys }, allow_blank: true
  end
  validates :instagram_url, :facebook_url, :home_headline_url, :home_video_url, :feature_url, :feature_embed_url,
    format: { with: %r{\Ahttps?://}i, message: "must start with http:// or https://" }, allow_blank: true
  validate :images_are_images

  before_validation :normalize_colors

  # The row, or an unsaved one (all defaults) before anyone has saved it.
  def self.current
    first || new
  end

  # The value to use: what's saved, or the default when nothing is. An
  # empty string is kept, so admins can clear a field (say, to hide the
  # Facebook icon or the headline).
  def setting(name)
    value = self[name]
    value.nil? ? DEFAULTS.fetch(name.to_sym) : value.to_s
  end

  # The CSS custom properties the chosen option of a STYLE_CHOICES setting sets.
  def style_vars(field)
    options = STYLE_CHOICES.fetch(field)[:options]
    options.fetch(setting(field), options.fetch(DEFAULTS.fetch(field)))
  end

  # The /contact page's tiles: the saved ones once an admin has saved the
  # page, the band site's until then (unsaved, so the form saves them).
  def contact_tile_list
    return contact_tiles.reject(&:marked_for_destruction?) if contact_tiles_customized?

    DEFAULT_CONTACT_TILES.each_with_index.map { |attrs, index| ContactTile.new(attrs.merge(position: index)) }
  end

  def font_stack(field)
    FONTS.fetch(setting(field), FONTS.fetch(DEFAULTS.fetch(field))).fetch(:stack)
  end

  # Google Fonts stylesheet URL for the chosen fonts, or nil if none needs one.
  def google_fonts_url
    families = FONT_FIELDS.keys.filter_map { |field| FONTS.dig(setting(field), :google) }.uniq
    return if families.empty?

    "https://fonts.googleapis.com/css2?#{families.map { |f| "family=#{f}" }.join("&")}&display=swap"
  end

  # [[label, url], ...] from the "Label | URL" lines in nav_links.
  def nav_link_list
    setting(:nav_links).lines.filter_map do |line|
      label, url = line.split("|", 2).map(&:strip)
      [ label, url ] if label.present? && url.present? && url.match?(%r{\A(https?://|/)}i)
    end
  end

  # The YouTube video id from home_video_url, or nil.
  def home_video_id
    url = setting(:home_video_url)
    url[%r{(?:youtube\.com/(?:watch\?(?:.*&)?v=|embed/|shorts/)|youtu\.be/)([\w-]{11})}, 1]
  end

  # Spotify's embeddable player URL for feature_embed_url, or nil.
  def feature_embed_src
    url = setting(:feature_embed_url)
    match = url.match(%r{open\.spotify\.com/(?:embed/)?(track|album|playlist|artist|episode)/(\w+)})
    "https://open.spotify.com/embed/#{match[1]}/#{match[2]}" if match
  end

  # custom_css, made safe to put inside a <style> tag.
  def safe_custom_css
    setting(:custom_css).gsub(%r{</}, "<\\/")
  end

  # A cache-busting key for the CSS variables block.
  def version
    updated_at.to_i
  end

  private

    def normalize_colors
      ALL_COLORS.each_key do |field|
        value = self[field].to_s.strip.downcase
        value = "##{value}" if value.match?(/\A\h{6}\z/)
        self[field] = value.presence
      end
    end

    def images_are_images
      IMAGES.each_key do |name|
        file = public_send(name)
        next unless file.attached? && file.blob.new_record?

        errors.add(name, "must be a PNG, JPEG, GIF or WebP image") unless IMAGE_TYPES.include?(file.blob.content_type)
        errors.add(name, "must be smaller than 10 MB") if file.blob.byte_size > MAX_IMAGE_SIZE
      end
    end
end
