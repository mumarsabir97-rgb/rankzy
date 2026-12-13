require "test_helper"

class ResendDeliveryTest < ActionMailer::TestCase
  test "builds the Resend API payload with both parts" do
    listing = create_listing(name: "Kapra AI", contact_email: "u@kapra.pk")
    payment = listing.payments.create!(amount: 2_000, kind: "claim")
    payment.reject!(note: "TID not found")
    mail = PaymentMailer.with(payment: payment).rejected.message

    payload = ResendDelivery.payload(mail)
    assert_equal [ "u@kapra.pk" ], payload[:to]
    assert_match "onboarding@resend.dev", payload[:from]
    assert_match "couldn't confirm", payload[:subject]
    assert_match "TID not found", payload[:html]
    assert_match "TID not found", payload[:text]
    assert JSON.generate(payload)
  end

  test "raises when Resend refuses, so the failure shows up in the logs" do
    mail = Mail.new(from: "a@rankzy.live", to: "b@example.com", subject: "Hi", body: "Hello")
    refused = Net::HTTPForbidden.new("1.1", "403", "Forbidden")
    refused.instance_variable_set(:@read, true)
    refused.instance_variable_set(:@body, '{"message":"domain not verified"}')

    delivery = ResendDelivery.new(api_key: "re_test")
    sent = nil
    delivery.define_singleton_method(:post) { |request| sent = request; refused }

    error = assert_raises(ResendDelivery::Error) { delivery.deliver!(mail) }
    assert_match "domain not verified", error.message
    assert_equal "Bearer re_test", sent["Authorization"]
    assert_equal "Hello", JSON.parse(sent.body)["text"]
  end
end
