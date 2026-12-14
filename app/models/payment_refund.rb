class PaymentRefund < ApplicationRecord
  ACTIONS = %w[refund chargeback chargeback_reverse].freeze

  belongs_to :payment

  validates :action, inclusion: { in: ACTIONS }
  validates :amount, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
