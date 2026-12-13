# Top nav settings for the site design (see SiteDesign::STYLE_CHOICES).
class AddNavStylesToSiteDesigns < ActiveRecord::Migration[8.1]
  def change
    add_column :site_designs, :nav_hover_color, :string
    add_column :site_designs, :nav_style, :string
    add_column :site_designs, :nav_size, :string
    add_column :site_designs, :nav_text_case, :string
    add_column :site_designs, :nav_font_weight, :string
    add_column :site_designs, :nav_alignment, :string
  end
end
