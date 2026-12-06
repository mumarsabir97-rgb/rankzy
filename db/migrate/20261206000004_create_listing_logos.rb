class CreateListingLogos < ActiveRecord::Migration[8.1]
  # Logos live in their own table so listing queries never load image bytes.
  def change
    create_table :listing_logos do |t|
      t.references :listing, null: false, foreign_key: true, index: { unique: true }
      t.binary :data, null: false
      t.string :content_type, null: false
      t.string :source_url
      t.timestamps
    end
    add_column :listings, :logo_updated_at, :datetime
  end
end
