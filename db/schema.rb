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

ActiveRecord::Schema[8.1].define(version: 2026_08_16_145721) do
  create_table "operations", force: :cascade do |t|
    t.string "actor"
    t.datetime "created_at", null: false
    t.string "kind"
    t.string "node"
    t.text "payload"
    t.integer "seq"
    t.datetime "updated_at", null: false
    t.integer "workspace_id", null: false
    t.index ["workspace_id"], name: "index_operations_on_workspace_id"
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email"
    t.string "name"
    t.string "password_digest"
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  create_table "workspaces", force: :cascade do |t|
    t.json "blocks", default: []
    t.string "body_text"
    t.datetime "created_at", null: false
    t.string "headline"
    t.integer "max_capacity"
    t.string "meta_description"
    t.string "meta_title"
    t.string "name"
    t.json "pages", default: []
    t.boolean "published", default: false
    t.datetime "published_at"
    t.string "target"
    t.string "token_digest"
    t.datetime "updated_at", null: false
    t.integer "user_id"
    t.index ["name"], name: "index_workspaces_on_name"
    t.index ["user_id"], name: "index_workspaces_on_user_id"
  end

  add_foreign_key "operations", "workspaces"
  add_foreign_key "workspaces", "users"
end
