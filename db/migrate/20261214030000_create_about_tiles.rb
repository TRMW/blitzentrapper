# The /about page: layout settings on site_designs, and its tiles. Until an
# admin saves the tiles (about_tiles_customized), the page shows
# SiteDesign::DEFAULT_ABOUT_TILES.
class CreateAboutTiles < ActiveRecord::Migration[8.1]
  def change
    add_column :site_designs, :about_title, :string
    add_column :site_designs, :about_columns, :string
    add_column :site_designs, :about_gap, :string
    add_column :site_designs, :about_tile_height, :string
    add_column :site_designs, :about_tiles_customized, :boolean, default: false, null: false

    create_table :about_tiles do |t|
      t.references :site_design, null: false, foreign_key: true
      t.integer :position, null: false, default: 0
      t.string :kind, null: false, default: "text"
      t.string :heading
      t.text :body
      t.string :background_color
      t.string :text_color
      t.string :text_align
      t.boolean :wide, null: false, default: false
      t.string :image_fit
      t.string :link_url
      t.string :default_image
      t.timestamps
    end
  end
end
