class CreatePaymentRefunds < ActiveRecord::Migration[8.1]
  # Money taken back from a card payment: a refund or chargeback in Paddle (or a chargeback reversed, which
  # gives it back). One row per Paddle adjustment, so a repeated webhook can't take the money off twice.
  def change
    create_table :payment_refunds do |t|
      t.references :payment, null: false, foreign_key: true
      t.string :paddle_adjustment_id, null: false
      t.string :action, null: false          # refund, chargeback or chargeback_reverse
      t.bigint :amount, null: false          # rupees taken off the listing (given back for chargeback_reverse)
      t.integer :usd_cents
      t.timestamps
    end
    add_index :payment_refunds, :paddle_adjustment_id, unique: true
    add_column :payments, :refunded_amount, :bigint, default: 0, null: false
  end
end
