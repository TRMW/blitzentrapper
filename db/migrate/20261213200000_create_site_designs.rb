# One row of admin-editable look-and-feel settings (SiteDesign). A NULL
# column means "use the built-in default" (SiteDesign::DEFAULTS), so the
# defaults can change in code without touching the row. Page content
# (/home, /contact) lives in pages (CreatePages).
class CreateSiteDesigns < ActiveRecord::Migration[8.1]
  def change
    create_table :site_designs do |t|
      # Colors (hex, e.g. #fff86b)
      t.string :accent_color
      t.string :accent_text_color
      t.string :background_color
      t.string :header_color
      t.string :header_text_color
      t.string :panel_color
      t.string :text_color
      t.string :link_color

      # Fonts (names from SiteDesign::FONTS)
      t.string :heading_font
      t.string :body_font
      t.string :nav_font

      # Header
      t.text :nav_links
      t.string :instagram_url
      t.string :facebook_url

      t.text :custom_css

      t.timestamps

      # Buttons, links and the top nav (see SiteDesign::STYLE_CHOICES)
      t.string :button_color
      t.string :button_text_color
      t.string :content_link_color
      t.string :button_shape
      t.string :nav_button_shape
      t.string :link_underline
      t.string :nav_hover_color
      t.string :nav_style
      t.string :nav_size
      t.string :nav_text_case
      t.string :nav_font_weight
      t.string :nav_alignment
    end
  end
end
