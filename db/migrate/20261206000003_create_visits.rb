class CreateVisits < ActiveRecord::Migration[8.1]
  # One row per visitor per day. No IP address is stored: visitor_hash is a one-way hash
  # of IP + browser + a salt that changes every day, so visitors can't be followed across days.
  def change
    create_table :visits do |t|
      t.date :day, null: false
      t.string :visitor_hash, null: false
      t.integer :views, null: false, default: 1
      t.string :country
      t.string :region_code
      t.string :region
      t.string :city
      t.float :latitude
      t.float :longitude
      t.timestamps
    end
    add_index :visits, %i[day visitor_hash], unique: true
    add_index :visits, :updated_at
  end
end
