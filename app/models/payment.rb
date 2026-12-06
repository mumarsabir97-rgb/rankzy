class Payment < ApplicationRecord
  PAY_METHODS = {
    "raast" => "Raast",
    "jazzcash" => "JazzCash",
    "easypaisa" => "Easypaisa",
    "bank" => "Bank transfer"
  }.freeze

  class InvalidTransition < StandardError; end

  enum :status, {
    awaiting_payment: "awaiting_payment",
    submitted: "submitted",
    approved: "approved",
    rejected: "rejected"
  }, default: "awaiting_payment"

  # "claim" = first payment for a listing, "topup" = raising an existing total.
  enum :kind, { claim: "claim", topup: "topup" }

  belongs_to :listing
  has_secure_token :token, length: 32

  before_validation :normalize_reference

  validates :amount, numericality: { only_integer: true, greater_than: 0 }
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

  # Money confirmed (by an admin today, or by a gateway webhook later): credit the listing.
  def approve!(note: nil)
    transaction do
      lock!
      raise InvalidTransition, "Payment is already #{status}" unless awaiting_payment? || submitted?

      listing.lock!
      update!(status: "approved", approved_at: Time.current, admin_note: note.presence)

      attrs = { total_amount: listing.total_amount + amount }
      if listing.pending?
        attrs[:status] = "active"
        attrs[:activated_at] = Time.current
      end
      listing.update!(attrs)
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

  def normalize_reference
    self.reference = reference.to_s.strip.upcase.presence
  end
end
