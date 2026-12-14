# The /contact page: layout settings on site_designs, and its tiles. Until an
# admin saves the tiles (contact_tiles_customized), the page shows
# SiteDesign::DEFAULT_CONTACT_TILES.
class CreateContactTiles < ActiveRecord::Migration[8.1]
  def change
    add_column :site_designs, :contact_title, :string
    add_column :site_designs, :contact_columns, :string
    add_column :site_designs, :contact_gap, :string
    add_column :site_designs, :contact_tile_height, :string
    add_column :site_designs, :contact_tiles_customized, :boolean, default: false, null: false

    create_table :contact_tiles do |t|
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
