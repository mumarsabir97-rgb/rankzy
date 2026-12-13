require "test_helper"

class PaymentMailerTest < ActionMailer::TestCase
  setup do
    @listing = create_listing(name: "Kapra AI", contact_email: "u@kapra.pk")
  end

  test "received lists the payment details" do
    payment = @listing.payments.create!(amount: 2_000, kind: "claim")
    payment.submit_proof(pay_method: "raast", reference: "rst998877", payer_name: "Umar")

    mail = PaymentMailer.with(payment: payment).received
    assert_equal [ "u@kapra.pk" ], mail.to
    assert_match payment.display_reference, mail.subject
    [ mail.html_part, mail.text_part ].each do |part|
      body = part.body.to_s
      assert_match "Rs 2,000", body
      assert_match "RST998877", body
      assert_match "Raast", body
      assert_match "/payments/#{payment.token}", body
    end
  end

  test "approved gives the rank and the private manage link" do
    create_listing(name: "Leader", total: 9_000)
    payment = @listing.payments.create!(amount: 2_000, kind: "claim")
    payment.approve!

    mail = PaymentMailer.with(payment: payment).approved
    assert_equal "You're live on Rankzy at #2", mail.subject
    assert_match "/manage/#{@listing.manage_token}", mail.html_part.body.to_s
    assert_match "/manage/#{@listing.manage_token}", mail.text_part.body.to_s

    topup = @listing.payments.create!(amount: 8_000, kind: "topup")
    topup.approve!
    mail = PaymentMailer.with(payment: topup).approved
    assert_equal "Raise confirmed: Kapra AI is now #1", mail.subject
    assert_match "Rs 10,000", mail.text_part.body.to_s
  end

  test "rejected gives the reason" do
    payment = @listing.payments.create!(amount: 2_000, kind: "claim")
    payment.reject!(note: "TID not found")

    mail = PaymentMailer.with(payment: payment).rejected
    assert_match "couldn't confirm", mail.subject
    assert_match "Reason: TID not found", mail.text_part.body.to_s
    assert_match "Reason: TID not found", mail.html_part.body.to_s
  end
end
