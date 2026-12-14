# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_14_040000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "contact_tiles", force: :cascade do |t|
    t.bigint "site_design_id", null: false
    t.integer "position", default: 0, null: false
    t.string "kind", default: "text", null: false
    t.string "heading"
    t.text "body"
    t.string "background_color"
    t.string "text_color"
    t.string "text_align"
    t.boolean "wide", default: false, null: false
    t.string "image_fit"
    t.string "link_url"
    t.string "default_image"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["site_design_id"], name: "index_contact_tiles_on_site_design_id"
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.bigint "byte_size", null: false
    t.string "checksum", null: false
    t.datetime "created_at", null: false
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "archive_recordings", force: :cascade do |t|
    t.string "identifier", null: false
    t.integer "show_id"
    t.date "recorded_on"
    t.string "title"
    t.string "venue"
    t.string "coverage"
    t.text "source"
    t.text "lineage"
    t.string "taper"
    t.string "collection"
    t.string "kind", default: "audience", null: false
    t.string "match_status", default: "unmatched", null: false
    t.boolean "manual", default: false, null: false
    t.integer "duplicate_of_id"
    t.datetime "archive_updated_at"
    t.datetime "synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "tracks", default: [], null: false
    t.jsonb "photos"
    t.index ["identifier"], name: "index_archive_recordings_on_identifier", unique: true
    t.index ["show_id", "match_status"], name: "index_archive_recordings_on_show_id_and_match_status"
  end

  create_table "posts", id: :serial, force: :cascade do |t|
    t.text "body"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.integer "user_id"
    t.integer "postable_id"
    t.string "postable_type"
    t.boolean "visible", default: true
    t.string "held_reason"
    t.index ["created_at"], name: "index_posts_on_created_at"
    t.index ["postable_id"], name: "index_posts_on_postable_id"
    t.index ["postable_type", "postable_id", "created_at"], name: "index_posts_on_postable_and_created_at"
    t.index ["postable_type"], name: "index_posts_on_postable_type"
    t.index ["user_id"], name: "index_posts_on_user_id"
    t.index ["visible"], name: "index_posts_on_visible"
  end

  create_table "records", id: :serial, force: :cascade do |t|
    t.string "title"
    t.date "release_date"
    t.string "label"
    t.text "buy_buttons"
    t.text "player"
    t.string "edition"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.text "description"
    t.string "slug"
    t.string "cover_file_name"
  end

  create_table "setlistings", id: :serial, force: :cascade do |t|
    t.datetime "created_at"
    t.datetime "updated_at"
    t.integer "show_id"
    t.integer "song_id"
    t.integer "position"
    t.index ["show_id"], name: "index_setlistings_on_show_id"
    t.index ["song_id"], name: "index_setlistings_on_song_id"
  end

  create_table "shows", id: :serial, force: :cascade do |t|
    t.string "city"
    t.string "region"
    t.date "date"
    t.string "venue"
    t.string "ticket_link"
    t.text "notes"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.integer "bit_id"
    t.string "status"
    t.string "country"
    t.decimal "latitude"
    t.decimal "longitude"
    t.time "time"
    t.date "enddate"
    t.boolean "festival_dupe", default: false
    t.datetime "last_post_date"
    t.boolean "manual", default: false
    t.boolean "visible", default: true
    t.integer "encore", default: 20
    t.index ["visible"], name: "index_shows_on_visible"
  end

  create_table "site_designs", force: :cascade do |t|
    t.string "accent_color"
    t.string "accent_text_color"
    t.string "background_color"
    t.string "header_color"
    t.string "header_text_color"
    t.string "panel_color"
    t.string "text_color"
    t.string "link_color"
    t.string "heading_font"
    t.string "body_font"
    t.string "nav_font"
    t.text "nav_links"
    t.string "instagram_url"
    t.string "facebook_url"
    t.string "home_headline"
    t.string "home_headline_url"
    t.text "home_body"
    t.string "home_video_url"
    t.string "feature_heading"
    t.text "feature_body"
    t.string "feature_url"
    t.string "feature_embed_url"
    t.text "custom_css"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "button_color"
    t.string "button_text_color"
    t.string "content_link_color"
    t.string "button_shape"
    t.string "nav_button_shape"
    t.string "link_underline"
    t.string "nav_hover_color"
    t.string "nav_style"
    t.string "nav_size"
    t.string "nav_text_case"
    t.string "nav_font_weight"
    t.string "nav_alignment"
    t.string "contact_title"
    t.string "contact_columns"
    t.string "contact_gap"
    t.string "contact_tile_height"
    t.boolean "contact_tiles_customized", default: false, null: false
  end

  create_table "songs", id: :serial, force: :cascade do |t|
    t.string "title"
    t.text "player"
    t.text "lyrics"
    t.datetime "created_at"
    t.datetime "updated_at"
  end

  create_table "topics", id: :serial, force: :cascade do |t|
    t.string "title"
    t.string "slug"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.boolean "sticky"
    t.boolean "delete_me"
    t.datetime "last_post_date"
    t.index ["last_post_date"], name: "index_topics_on_last_post_date"
    t.index ["slug"], name: "index_topics_on_slug"
  end

  create_table "tracklistings", id: :serial, force: :cascade do |t|
    t.integer "record_id"
    t.integer "song_id"
    t.integer "track_number"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["record_id"], name: "index_tracklistings_on_record_id"
    t.index ["song_id"], name: "index_tracklistings_on_song_id"
  end

  create_table "traffic_counts", force: :cascade do |t|
    t.date "day", null: false
    t.string "dimension", null: false
    t.string "value", null: false
    t.integer "count", default: 0, null: false
    t.index ["day", "dimension", "value"], name: "index_traffic_counts_on_day_and_dimension_and_value", unique: true
  end

  create_table "users", id: :serial, force: :cascade do |t|
    t.string "login", null: false
    t.string "email"
    t.string "url"
    t.string "crypted_password"
    t.string "password_salt"
    t.string "persistence_token", null: false
    t.integer "login_count", default: 0, null: false
    t.datetime "last_request_at"
    t.datetime "last_login_at"
    t.datetime "current_login_at"
    t.string "last_login_ip"
    t.string "current_login_ip"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.string "name"
    t.integer "delete_me"
    t.string "location"
    t.string "occupation"
    t.string "interests"
    t.string "slug"
    t.string "avatar_file_name"
    t.string "oauth2_token"
    t.string "fbid"
    t.index ["oauth2_token"], name: "index_users_on_oauth2_token"
    t.index ["slug"], name: "index_users_on_slug"
  end

  create_table "videos", id: :serial, force: :cascade do |t|
    t.string "hometown"
    t.text "description"
    t.string "clip_file_name"
    t.string "clip_content_type"
    t.integer "clip_file_size"
    t.datetime "clip_updated_at"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.integer "user_id"
  end

  add_foreign_key "contact_tiles", "site_designs"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "archive_recordings", "archive_recordings", column: "duplicate_of_id", on_delete: :nullify
  add_foreign_key "archive_recordings", "shows", on_delete: :nullify
end
