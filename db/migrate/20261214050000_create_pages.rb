# Pages built with the Puck editor at /admin/pages: /home, /contact and any
# page an admin adds. `data` is the editor's JSON (Puck's Data shape: root
# props plus a tree of blocks), which PagesHelper renders.
class CreatePages < ActiveRecord::Migration[8.1]
  def change
    create_table :pages do |t|
      t.string :slug, null: false
      t.jsonb :data, null: false, default: {}
      t.timestamps
    end
    add_index :pages, :slug, unique: true
  end
end
