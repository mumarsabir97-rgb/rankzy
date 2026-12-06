class CreatePayments < ActiveRecord::Migration[8.0]
  def change
    create_table :payments do |t|
      t.references :listing, null: false, foreign_key: true
      t.bigint :amount, null: false
      t.string :kind, null: false
      t.string :provider, null: false, default: "manual"
      t.string :status, null: false, default: "awaiting_payment"
      t.string :pay_method
      t.string :reference
      t.string :payer_name
      t.string :token, null: false
      t.string :admin_note
      t.datetime :submitted_at
      t.datetime :approved_at
      t.timestamps
    end

    add_index :payments, :token, unique: true
    add_index :payments, [ :status, :approved_at ]
    # A transaction ID can only be used once, so a single payment can't unlock two ranks.
    add_index :payments, :reference, unique: true, where: "reference IS NOT NULL"
  end
end
