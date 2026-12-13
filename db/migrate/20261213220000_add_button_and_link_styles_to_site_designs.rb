# Button and link settings for the site design (see SiteDesign::STYLE_CHOICES).
class AddButtonAndLinkStylesToSiteDesigns < ActiveRecord::Migration[8.1]
  def change
    add_column :site_designs, :button_color, :string
    add_column :site_designs, :button_text_color, :string
    add_column :site_designs, :content_link_color, :string
    add_column :site_designs, :button_shape, :string
    add_column :site_designs, :nav_button_shape, :string
    add_column :site_designs, :link_underline, :string
  end
end
