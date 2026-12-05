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

ActiveRecord::Schema[8.1].define(version: 2026_12_05_230000) do
  create_table "identities", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "provider", null: false
    t.string "uid", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["provider", "uid"], name: "index_identities_on_provider_and_uid", unique: true
    t.index ["user_id"], name: "index_identities_on_user_id"
  end

  create_table "moderation_events", force: :cascade do |t|
    t.integer "actor_id", null: false
    t.string "action", null: false
    t.string "target_type", null: false
    t.integer "target_id", null: false
    t.text "reason"
    t.datetime "created_at", null: false
    t.index ["actor_id"], name: "index_moderation_events_on_actor_id"
    t.index ["target_type", "target_id"], name: "index_moderation_events_on_target"
  end

  create_table "post_technologies", force: :cascade do |t|
    t.integer "post_id", null: false
    t.integer "technology_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id", "technology_id"], name: "index_post_technologies_on_post_id_and_technology_id", unique: true
    t.index ["technology_id"], name: "index_post_technologies_on_technology_id"
  end

  create_table "post_topics", force: :cascade do |t|
    t.integer "post_id", null: false
    t.integer "topic_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id", "topic_id"], name: "index_post_topics_on_post_id_and_topic_id", unique: true
    t.index ["topic_id"], name: "index_post_topics_on_topic_id"
  end

  create_table "posts", force: :cascade do |t|
    t.integer "author_id", null: false
    t.string "title", null: false
    t.string "slug", null: false
    t.text "body", default: "", null: false
    t.text "summary"
    t.string "status", default: "draft", null: false
    t.string "license", default: "CC-BY-4.0", null: false
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["author_id", "published_at"], name: "index_posts_on_author_id_and_published_at"
    t.index ["slug"], name: "index_posts_on_slug", unique: true
  end

  create_table "sessions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.integer "user_id", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "stars", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "starred", default: false, null: false
    t.integer "technology_id", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["technology_id"], name: "index_stars_on_technology_id"
    t.index ["user_id"], name: "index_stars_on_user_id"
  end

  create_table "technologies", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "github_url"
    t.string "name"
    t.datetime "updated_at", null: false
    t.string "slug"
    t.boolean "reviewed", default: false, null: false
    t.text "description"
    t.string "homepage_url"
    t.string "github_repo"
    t.integer "github_stars"
    t.text "github_description"
    t.boolean "github_archived"
    t.datetime "github_pushed_at"
    t.string "github_license"
    t.string "github_language"
    t.string "github_etag"
    t.datetime "github_fetched_at"
    t.index "lower(github_repo)", name: "index_technologies_on_lower_github_repo", unique: true
    t.index "lower(name)", name: "index_technologies_on_lower_name", unique: true
    t.index ["github_url"], name: "index_technologies_on_github_url"
    t.index ["slug"], name: "index_technologies_on_slug", unique: true
  end

  create_table "technology_links", force: :cascade do |t|
    t.integer "from_id", null: false
    t.integer "to_id", null: false
    t.string "kind", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["from_id", "to_id", "kind"], name: "index_technology_links_on_from_id_and_to_id_and_kind", unique: true
    t.index ["to_id"], name: "index_technology_links_on_to_id"
  end

  create_table "topics", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.integer "parent_id"
    t.text "description"
    t.boolean "reviewed", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower(name)", name: "index_topics_on_lower_name", unique: true
    t.index ["parent_id"], name: "index_topics_on_parent_id"
    t.index ["slug"], name: "index_topics_on_slug", unique: true
  end

  create_table "uploads", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "path", null: false
    t.integer "byte_size", null: false
    t.string "content_type", null: false
    t.datetime "created_at", null: false
    t.index ["path"], name: "index_uploads_on_path", unique: true
    t.index ["user_id"], name: "index_uploads_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.boolean "adminFlag"
    t.datetime "created_at", null: false
    t.string "email_address"
    t.string "password_digest"
    t.datetime "updated_at", null: false
    t.string "username"
    t.string "name"
    t.string "avatar_url"
    t.string "role", default: "member", null: false
    t.datetime "accepted_license_at"
    t.string "accepted_license"
    t.datetime "suspended_at"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  add_foreign_key "identities", "users"
  add_foreign_key "moderation_events", "users", column: "actor_id"
  add_foreign_key "post_technologies", "posts"
  add_foreign_key "post_technologies", "technologies"
  add_foreign_key "post_topics", "posts"
  add_foreign_key "post_topics", "topics"
  add_foreign_key "posts", "users", column: "author_id"
  add_foreign_key "sessions", "users"
  add_foreign_key "stars", "technologies"
  add_foreign_key "stars", "users"
  add_foreign_key "technology_links", "technologies", column: "from_id"
  add_foreign_key "technology_links", "technologies", column: "to_id"
  add_foreign_key "topics", "topics", column: "parent_id"
  add_foreign_key "uploads", "users"

  # Virtual tables defined in this database.
  # Note that virtual tables may not work with other database engines. Be careful if changing database.
  create_virtual_table "post_search", "fts5", ["title", "summary", "body", "tokenize='porter unicode61'"]
end
