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

ActiveRecord::Schema[8.1].define(version: 2026_12_14_000002) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "listing_logos", force: :cascade do |t|
    t.bigint "listing_id", null: false
    t.binary "data", null: false
    t.string "content_type", null: false
    t.string "source_url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["listing_id"], name: "index_listing_logos_on_listing_id", unique: true
  end

  create_table "listings", force: :cascade do |t|
    t.string "name", null: false
    t.string "tagline", null: false
    t.string "url", null: false
    t.string "category", null: false
    t.string "slug", null: false
    t.string "contact_email", null: false
    t.string "contact_phone"
    t.string "status", default: "pending", null: false
    t.bigint "total_amount", default: 0, null: false
    t.integer "clicks_count", default: 0, null: false
    t.string "manage_token", null: false
    t.datetime "activated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "logo_updated_at"
    t.index ["category"], name: "index_listings_on_category"
    t.index ["manage_token"], name: "index_listings_on_manage_token", unique: true
    t.index ["slug"], name: "index_listings_on_slug", unique: true
    t.index ["status", "total_amount", "activated_at"], name: "index_listings_on_status_and_total_amount_and_activated_at"
    t.index ["url"], name: "index_listings_on_url"
  end

  create_table "payment_refunds", force: :cascade do |t|
    t.bigint "payment_id", null: false
    t.string "paddle_adjustment_id", null: false
    t.string "action", null: false
    t.bigint "amount", null: false
    t.integer "usd_cents"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["paddle_adjustment_id"], name: "index_payment_refunds_on_paddle_adjustment_id", unique: true
    t.index ["payment_id"], name: "index_payment_refunds_on_payment_id"
  end

  create_table "payments", force: :cascade do |t|
    t.bigint "listing_id", null: false
    t.bigint "amount", null: false
    t.string "kind", null: false
    t.string "provider", default: "manual", null: false
    t.string "status", default: "awaiting_payment", null: false
    t.string "pay_method"
    t.string "reference"
    t.string "payer_name"
    t.string "token", null: false
    t.string "admin_note"
    t.datetime "submitted_at"
    t.datetime "approved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "paddle_transaction_id"
    t.integer "usd_cents"
    t.bigint "refunded_amount", default: 0, null: false
    t.index ["listing_id"], name: "index_payments_on_listing_id"
    t.index ["paddle_transaction_id"], name: "index_payments_on_paddle_transaction_id", unique: true, where: "(paddle_transaction_id IS NOT NULL)"
    t.index ["reference"], name: "index_payments_on_reference", unique: true, where: "(reference IS NOT NULL)"
    t.index ["status", "approved_at"], name: "index_payments_on_status_and_approved_at"
    t.index ["token"], name: "index_payments_on_token", unique: true
  end

  create_table "visits", force: :cascade do |t|
    t.date "day", null: false
    t.string "visitor_hash", null: false
    t.integer "views", default: 1, null: false
    t.string "country"
    t.string "region_code"
    t.string "region"
    t.string "city"
    t.float "latitude"
    t.float "longitude"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["day", "visitor_hash"], name: "index_visits_on_day_and_visitor_hash", unique: true
    t.index ["updated_at"], name: "index_visits_on_updated_at"
  end

  add_foreign_key "listing_logos", "listings"
  add_foreign_key "payment_refunds", "payments"
  add_foreign_key "payments", "listings"
end
