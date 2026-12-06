require "test_helper"

class PaymentTest < ActiveSupport::TestCase
  test "approving a claim activates the listing and sets its total" do
    listing = create_listing
    payment = listing.payments.create!(amount: 2_000, kind: "claim")
    assert listing.pending?

    payment.approve!
    listing.reload
    assert listing.active?
    assert_equal 2_000, listing.total_amount
    assert_not_nil listing.activated_at
  end

  test "a topup adds to the total" do
    listing = create_listing(total: 2_000)
    credit(listing, 1_500)
    assert_equal 3_500, listing.reload.total_amount
  end

  test "cannot approve twice" do
    listing = create_listing
    payment = listing.payments.create!(amount: 2_000, kind: "claim")
    payment.approve!
    assert_raises(Payment::InvalidTransition) { payment.approve! }
    assert_equal 2_000, listing.reload.total_amount
  end

  test "rejected payments are not credited" do
    listing = create_listing
    payment = listing.payments.create!(amount: 2_000, kind: "claim")
    payment.reject!(note: "TID not found")
    assert listing.reload.pending?
    assert_equal 0, listing.total_amount
  end

  test "submitting proof needs method, TID and name; TIDs are unique" do
    a = create_listing(name: "A").payments.create!(amount: 1_000, kind: "claim")
    refute a.submit_proof(pay_method: "", reference: "", payer_name: "")
    assert a.awaiting_payment?

    assert a.submit_proof(pay_method: "jazzcash", reference: " abc12345 ", payer_name: "Umar")
    assert_equal "ABC12345", a.reference

    b = create_listing(name: "B").payments.create!(amount: 1_000, kind: "claim")
    refute b.submit_proof(pay_method: "raast", reference: "abc12345", payer_name: "Ali")
    assert_includes b.errors[:reference].join, "already been used"
  end
end
