# Live recordings of shows on the Internet Archive (see ArchiveRecording).
class CreateArchiveRecordings < ActiveRecord::Migration[8.1]
  def change
    create_table :archive_recordings do |t|
      t.string :identifier, null: false
      t.integer :show_id
      t.date :recorded_on
      t.string :title
      t.string :venue
      t.string :coverage
      t.text :source
      t.text :lineage
      t.string :taper
      t.string :collection
      t.string :kind, null: false, default: "audience"
      t.string :match_status, null: false, default: "unmatched"
      t.boolean :manual, null: false, default: false
      t.integer :duplicate_of_id
      t.datetime :archive_updated_at
      t.datetime :synced_at
      t.timestamps
      # The recording's MP3s, for the show page's player:
      # [{ "file" => "bt...01.mp3", "title" => "Furr", "length" => 362 }, ...]
      t.jsonb :tracks, null: false, default: []
    end
    add_index :archive_recordings, :identifier, unique: true
    add_index :archive_recordings, [ :show_id, :match_status ]
    add_foreign_key :archive_recordings, :shows, on_delete: :nullify
    add_foreign_key :archive_recordings, :archive_recordings, column: :duplicate_of_id, on_delete: :nullify
  end
end
