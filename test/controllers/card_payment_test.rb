require "test_helper"

class CardPaymentTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper
  include PaddleTestHelper

  setup do
    enable_paddle
    @listing = create_listing(name: "Kapra AI")
    @payment = @listing.payments.create!(amount: 2_000, kind: "claim")
  end
  teardown { restore_paddle }

  test "no card option until Paddle is configured" do
    ENV["PADDLE_API_KEY"] = ""
    get payment_path(@payment)
    assert_response :success
    assert_select "#card-checkout", 0
    assert_select "script[src*='paddle.js']", 0
    assert_select ".account", minimum: 1
    post card_payment_path(@payment)
    assert_redirected_to payment_path(@payment)
    assert_nil @payment.reload.paddle_transaction_id
  end

  test "the payment page offers card in dollars alongside the rupee accounts" do
    get payment_path(@payment)
    assert_select "#card-checkout[data-token='test_client_token'][data-env='sandbox'][data-txn='']"
    assert_select "#card-checkout button", "Pay $7.15 by card"   # Rs 2,000 / 280, rounded up
    assert_select ".account", minimum: 1
    assert_select "script[src='https://cdn.paddle.com/paddle/v2/paddle.js']"
  end

  test "pay by card creates a Paddle transaction and opens the checkout for it" do
    given = nil
    stub_paddle(:create_transaction, ->(payment, usd_cents:, checkout_url:) {
      given = [ payment.id, usd_cents, checkout_url ]
      { "id" => "txn_01abc", "status" => "ready" }
    }) do
      post card_payment_path(@payment)
    end
    assert_redirected_to payment_path(@payment, checkout: "txn_01abc")
    assert_equal [ @payment.id, 715, payment_url(@payment) ], given
    @payment.reload
    assert_equal "txn_01abc", @payment.paddle_transaction_id
    assert_equal 715, @payment.usd_cents
    assert @payment.awaiting_payment?

    follow_redirect!
    assert_select "#card-checkout[data-txn='txn_01abc']"
    get payment_path(@payment, checkout: "txn_other")   # only the transaction we made is opened
    assert_select "#card-checkout[data-txn='']"
  end

  test "a Paddle error falls back to the rupee accounts" do
    stub_paddle(:create_transaction, ->(*, **) { raise Paddle::Error, "boom" }) do
      post card_payment_path(@payment)
    end
    assert_redirected_to payment_path(@payment)
    assert_match "Card checkout is unavailable", flash[:alert]
  end

  test "a signed transaction.completed webhook puts the listing live and emails the owner" do
    @payment.update!(paddle_transaction_id: "txn_01abc", usd_cents: 715)
    body = { event_type: "transaction.completed", data: paddle_transaction(@payment) }.to_json

    assert_enqueued_email_with PaymentMailer.with(payment: @payment), :approved do
      post paddle_webhook_path, params: body, headers: { "Content-Type" => "application/json", "Paddle-Signature" => paddle_signature(body) }
    end
    assert_response :ok
    @payment.reload
    assert @payment.approved?
    assert @payment.card?
    assert_equal "Card (Paddle)", @payment.pay_method_label
    assert_equal 715, @payment.usd_cents
    assert @listing.reload.active?
    assert_equal 2_000, @listing.total_amount

    # transaction.paid and transaction.completed both arrive, and Paddle retries: credit once, email once.
    assert_no_enqueued_emails do
      post paddle_webhook_path, params: body, headers: { "Content-Type" => "application/json", "Paddle-Signature" => paddle_signature(body) }
    end
    assert_response :ok
    assert_equal 2_000, @listing.reload.total_amount

    get payment_path(@payment)
    assert_select "h1", /on the board/
    assert_match "$7.15 by card", response.body
  end

  test "webhooks with a bad signature are refused" do
    body = { event_type: "transaction.completed", data: paddle_transaction(@payment) }.to_json
    post paddle_webhook_path, params: body, headers: { "Content-Type" => "application/json", "Paddle-Signature" => paddle_signature(body, secret: "wrong") }
    assert_response :unauthorized
    post paddle_webhook_path, params: body, headers: { "Content-Type" => "application/json" }
    assert_response :unauthorized
    assert @payment.reload.awaiting_payment?
  end

  test "webhooks for unpaid transactions, other events or another payment change nothing" do
    other = create_listing(name: "Other").payments.create!(amount: 1_000, kind: "claim")
    [
      { event_type: "transaction.created", data: paddle_transaction(@payment) },
      { event_type: "transaction.completed", data: paddle_transaction(@payment, status: "ready") },
      { event_type: "transaction.completed", data: paddle_transaction(@payment).merge("custom_data" => { "payment_token" => "nope" }) }
    ].each do |event|
      body = event.to_json
      post paddle_webhook_path, params: body, headers: { "Content-Type" => "application/json", "Paddle-Signature" => paddle_signature(body) }
      assert_response :ok
    end
    assert @payment.reload.awaiting_payment?
    assert other.reload.awaiting_payment?
  end

  test "a card payment for an already settled payment is logged, not double-credited" do
    @payment.update!(paddle_transaction_id: "txn_01abc")
    @payment.approve!   # e.g. the admin approved a Raast transfer first
    body = { event_type: "transaction.completed", data: paddle_transaction(@payment) }.to_json
    post paddle_webhook_path, params: body, headers: { "Content-Type" => "application/json", "Paddle-Signature" => paddle_signature(body) }
    assert_response :ok
    assert_equal 2_000, @listing.reload.total_amount
    assert_not @payment.reload.card?
  end

  test "coming back from checkout asks Paddle and approves without waiting for the webhook" do
    @payment.update!(paddle_transaction_id: "txn_01abc", usd_cents: 715)
    asked = nil
    txn = paddle_transaction(@payment)
    stub_paddle(:fetch_transaction, ->(id) { asked = id; txn }) do
      assert_enqueued_email_with PaymentMailer.with(payment: @payment), :approved do
        get payment_path(@payment, card: "done")
      end
    end
    assert_equal "txn_01abc", asked
    assert @payment.reload.approved?
    assert_select "h1", /on the board/
  end

  test "coming back before Paddle has the money shows a self-refreshing wait" do
    @payment.update!(paddle_transaction_id: "txn_01abc", usd_cents: 715)
    txn = paddle_transaction(@payment, status: "billed")
    stub_paddle(:fetch_transaction, ->(_id) { txn }) do
      get payment_path(@payment, card: "done")
    end
    assert @payment.reload.awaiting_payment?
    assert_select "h1", "Confirming your card payment"
    assert_select "meta[http-equiv=refresh]"
  end

  test "admin lists card payments with the dollar amount and Paddle's id" do
    ENV["ADMIN_PASSWORD"] = "secret"
    sign_in_admin
    @payment.update!(paddle_transaction_id: "txn_01abc")
    @payment.approve_card!(paddle_transaction(@payment))
    get admin_payments_path(status: "approved")
    assert_select "td", "Card (Paddle)"
    assert_select "td code", "txn_01abc"
    assert_match "$7.15", response.body
  end

  def card_paid!
    @payment.update!(paddle_transaction_id: "txn_01abc")
    @payment.approve_card!(paddle_transaction(@payment))
    @listing.reload
  end

  def adjustment_event(id:, action: "refund", status: "approved", type: "full", subtotal: "715", event: "adjustment.updated")
    { event_type: event, data: { id: id, action: action, status: status, type: type, transaction_id: "txn_01abc",
                                 totals: { subtotal: subtotal, currency_code: "USD" } } }.to_json
  end

  def post_signed(body)
    post paddle_webhook_path, params: body, headers: { "Content-Type" => "application/json", "Paddle-Signature" => paddle_signature(body) }
    assert_response :ok
  end

  test "an approved full refund takes the money off and the listing leaves the board, once" do
    card_paid!
    post_signed adjustment_event(id: "adj_1", status: "pending_approval", event: "adjustment.created")
    assert @payment.reload.approved?                 # not until Paddle approves it

    2.times { post_signed adjustment_event(id: "adj_1") }
    @payment.reload
    assert @payment.refunded?
    assert_equal 0, @payment.amount
    assert_equal 2_000, @payment.refunded_amount
    assert_equal 1, @payment.refunds.count
    @listing.reload
    assert_equal 0, @listing.total_amount
    assert @listing.pending?
    get root_path
    assert_no_match "Kapra AI", response.body
  end

  test "a partial refund takes off its share and keeps the rest of the rank" do
    other = create_listing(name: "Rival", total: 1_500)
    card_paid!                                       # Kapra 2,000 is #1, Rival #2
    assert_equal 1, @listing.rank
    post_signed adjustment_event(id: "adj_2", type: "partial", subtotal: "286")   # 40% of $7.15
    @payment.reload
    assert @payment.approved?
    assert_equal 1_200, @payment.amount
    assert_equal 800, @payment.refunded_amount
    assert_equal 1_200, @listing.reload.total_amount
    assert_equal 2, @listing.rank
    assert_equal 1, other.reload.rank
  end

  test "a chargeback comes off and a reversed chargeback puts it back" do
    card_paid!
    post_signed adjustment_event(id: "adj_cb", action: "chargeback", event: "adjustment.created")
    assert @payment.reload.refunded?
    assert @listing.reload.pending?
    post_signed adjustment_event(id: "adj_cbr", action: "chargeback_reverse", event: "adjustment.created")
    @payment.reload
    assert @payment.approved?
    assert_equal 2_000, @payment.amount
    assert_equal 0, @payment.refunded_amount
    @listing.reload
    assert @listing.active?
    assert_equal 2_000, @listing.total_amount
  end

  test "credits and unknown transactions change nothing" do
    card_paid!
    post_signed adjustment_event(id: "adj_c", action: "credit")
    body = adjustment_event(id: "adj_x").sub("txn_01abc", "txn_unknown")
    post_signed body
    assert_equal 2_000, @listing.reload.total_amount
    assert @payment.reload.approved?
  end
end

