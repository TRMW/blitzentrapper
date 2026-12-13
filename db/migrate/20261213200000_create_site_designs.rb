# One row of admin-editable look-and-feel settings (SiteDesign). A NULL
# column means "use the built-in default" (SiteDesign::DEFAULTS), so the
# defaults can change in code without touching the row.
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

      # /home
      t.string :home_headline
      t.string :home_headline_url
      t.text :home_body
      t.string :home_video_url
      t.string :feature_heading
      t.text :feature_body
      t.string :feature_url
      t.string :feature_embed_url

      t.text :custom_css

      t.timestamps
    end
  end
end
