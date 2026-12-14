class AddPaddleToPayments < ActiveRecord::Migration[8.1]
  # Card payments through Paddle. The bid itself stays in rupees (payments.amount);
  # these record the Paddle transaction and the USD cents it was charged at.
  def change
    add_column :payments, :paddle_transaction_id, :string
    add_column :payments, :usd_cents, :integer
    add_index :payments, :paddle_transaction_id, unique: true, where: "paddle_transaction_id IS NOT NULL"
  end
end
