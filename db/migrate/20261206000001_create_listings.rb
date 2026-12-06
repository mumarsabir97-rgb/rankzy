class CreateListings < ActiveRecord::Migration[8.0]
  def change
    create_table :listings do |t|
      t.string :name, null: false
      t.string :tagline, null: false
      t.string :url, null: false
      t.string :category, null: false
      t.string :slug, null: false
      t.string :contact_email, null: false
      t.string :contact_phone
      t.string :status, null: false, default: "pending"
      t.bigint :total_amount, null: false, default: 0
      t.integer :clicks_count, null: false, default: 0
      t.string :manage_token, null: false
      t.datetime :activated_at
      t.timestamps
    end

    add_index :listings, :slug, unique: true
    add_index :listings, :manage_token, unique: true
    add_index :listings, :url
    add_index :listings, [ :status, :total_amount, :activated_at ]
    add_index :listings, :category
  end
end
