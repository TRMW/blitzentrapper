class AddPhotosToArchiveRecordings < ActiveRecord::Migration[8.1]
  # nil until the sync has read the item's files, so it reads every
  # recording's files once after this ships, then only when an item changes.
  def change
    add_column :archive_recordings, :photos, :jsonb
  end
end
