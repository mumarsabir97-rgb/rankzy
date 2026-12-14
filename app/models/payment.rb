class Payment < ApplicationRecord
  PAY_METHODS = {
    "raast" => "Raast",
    "jazzcash" => "JazzCash",
    "easypaisa" => "Easypaisa",
    "bank" => "Bank transfer"
  }.freeze

  CARD_LABEL = "Card (Paddle)".freeze

  class InvalidTransition < StandardError; end

  enum :status, {
    awaiting_payment: "awaiting_payment",
    submitted: "submitted",
    approved: "approved",
    rejected: "rejected",
    refunded: "refunded"   # all of it given back (refund or chargeback); payments.amount is then 0
  }, default: "awaiting_payment"

  # "claim" = first payment for a listing, "topup" = raising an existing total.
  enum :kind, { claim: "claim", topup: "topup" }

  belongs_to :listing
  has_many :refunds, class_name: "PaymentRefund", dependent: :destroy
  has_secure_token :token, length: 32

  before_validation :normalize_reference

  # amount is what still counts towards the listing: the price paid, less anything refunded.
  validates :amount, numericality: { only_integer: true, greater_than: 0 }, unless: :refunded?
  validates :amount, numericality: { only_integer: true, equal_to: 0 }, if: :refunded?
  validates :provider, presence: true
  validates :pay_method, inclusion: { in: PAY_METHODS.keys, message: "must be picked from the list" }, if: :submitted?
  validates :reference, presence: true, length: { in: 4..40 }, if: :submitted?
  validates :reference, uniqueness: { message: "has already been used for another payment" }, allow_nil: true
  validates :payer_name, presence: true, length: { maximum: 80 }, if: :submitted?

  scope :in_progress, -> { where(status: %w[awaiting_payment submitted]) }

  def to_param
    token
  end

  def display_reference
    "RANKZY-#{id}"
  end

  def card?
    provider == "paddle"
  end

  def pay_method_label
    card? ? CARD_LABEL : PAY_METHODS[pay_method]
  end

  # Called when the buyer says "I've paid" and enters the transaction ID.
  def submit_proof(attrs)
    return false unless awaiting_payment?

    assign_attributes(attrs)
    self.status = "submitted"
    self.submitted_at = Time.current
    return true if save

    self.status = "awaiting_payment"
    self.submitted_at = nil
    false
  end

  # Money confirmed (by an admin, or by Paddle for a card payment): credit the listing.
  def approve!(note: nil, **extra)
    transaction do
      lock!
      raise InvalidTransition, "Payment is already #{status}" unless awaiting_payment? || submitted?

      listing.lock!
      update!(status: "approved", approved_at: Time.current, admin_note: note.presence, **extra)

      attrs = { total_amount: listing.total_amount + amount }
      if listing.pending?
        attrs[:status] = "active"
        attrs[:activated_at] = Time.current
      end
      listing.update!(attrs)
    end
  end

  # Paddle says this transaction is paid. Returns true when it approved the payment just now, false when
  # this transaction already did (Paddle sends transaction.paid and then transaction.completed).
  # Raises InvalidTransition if the payment was settled some other way, e.g. paid by card and by Raast.
  def approve_card!(paddle_transaction)
    txn_id = paddle_transaction.fetch("id")
    unless paddle_transaction.dig("custom_data", "payment_token") == token
      raise InvalidTransition, "Paddle transaction #{txn_id} belongs to another payment"
    end
    raise InvalidTransition, "Paddle transaction #{txn_id} is #{paddle_transaction['status']}, not paid" unless Paddle.paid?(paddle_transaction)

    charged = paddle_transaction.dig("details", "totals", "subtotal").presence
    with_lock do
      # Nothing is written on this path, so it doesn't matter whether the early return commits or rolls back.
      return false if approved? && paddle_transaction_id == txn_id

      approve!(provider: "paddle", pay_method: nil, reference: nil, paddle_transaction_id: txn_id,
               usd_cents: charged ? charged.to_i : usd_cents)
    end
    true
  end

  # A Paddle adjustment on this payment's transaction (https://developer.paddle.com/api-reference/adjustments).
  # An approved refund or chargeback takes the money back off the listing, so a refunded buyer can't keep the
  # rank; a reversed chargeback puts it back. Each adjustment counts once. Returns the PaymentRefund, or nil
  # when there was nothing to do.
  def apply_paddle_adjustment!(adjustment)
    action = adjustment["action"]
    return unless PaymentRefund::ACTIONS.include?(action) && adjustment["status"] == "approved"

    usd = adjustment.dig("totals", "subtotal").to_i
    transaction do
      lock!
      listing.lock!
      return if refunds.exists?(paddle_adjustment_id: adjustment.fetch("id"))
      return unless approved? || refunded?

      paid = amount + refunded_amount
      pkr =
        if action == "chargeback_reverse"
          [ rupees_for(usd, adjustment["type"], paid), refunded_amount ].min
        else
          [ rupees_for(usd, adjustment["type"], paid), amount ].min
        end
      sign = action == "chargeback_reverse" ? -1 : 1
      new_amount = amount - sign * pkr

      update!(amount: new_amount, refunded_amount: refunded_amount + sign * pkr,
              status: new_amount.zero? ? "refunded" : "approved")
      listing_total = listing.total_amount - sign * pkr
      listing_attrs = { total_amount: listing_total }
      listing_attrs[:status] = "pending" if listing.active? && listing_total <= 0
      listing_attrs[:status] = "active" if listing.pending? && listing_total.positive?
      listing.update!(listing_attrs)

      refunds.create!(paddle_adjustment_id: adjustment["id"], action: action, amount: pkr, usd_cents: usd.nonzero?)
    end
  end

  def reject!(note: nil)
    transaction do
      lock!
      raise InvalidTransition, "Payment is already #{status}" unless awaiting_payment? || submitted?

      update!(status: "rejected", admin_note: note.presence)
    end
  end

  private

  # Rupees an adjustment is worth: all of it for a full one, else its share of the dollars charged.
  def rupees_for(usd, type, paid)
    return paid if type == "full" || usd_cents.to_i.zero?

    (paid * usd.to_r / usd_cents).round
  end

  def normalize_reference
    self.reference = reference.to_s.strip.upcase.presence
  end
end
