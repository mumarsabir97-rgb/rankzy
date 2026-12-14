require "test_helper"

class PaddleTest < ActiveSupport::TestCase
  include PaddleTestHelper

  setup { enable_paddle }
  teardown { restore_paddle }

  test "enabled only with every key and a usable rate" do
    assert Paddle.enabled?
    ENV["PADDLE_PKR_PER_USD"] = "abc"
    assert_not Paddle.enabled?
    ENV["PADDLE_PKR_PER_USD"] = "280"
    ENV["PADDLE_WEBHOOK_SECRET"] = ""
    assert_not Paddle.enabled?
  end

  test "rupees to US cents, rounded up" do
    assert_equal 358, Paddle.usd_cents_for(1_000)   # 3.5714… → $3.58
    assert_equal 1000, Paddle.usd_cents_for(2_800)
    assert_equal "$3.58", Paddle.format_usd(358)
  end

  test "sandbox unless PADDLE_ENV is production" do
    assert_equal "sandbox-api.paddle.com", Paddle.api_base.host
    ENV["PADDLE_ENV"] = "production"
    assert_equal "api.paddle.com", Paddle.api_base.host
  end

  test "webhook signatures: right secret and fresh timestamp only" do
    body = '{"event_type":"transaction.paid"}'
    now = Time.current
    good = paddle_signature(body, at: now)
    assert Paddle.valid_signature?(body, good, now: now)
    assert_not Paddle.valid_signature?(body + " ", good, now: now)
    assert_not Paddle.valid_signature?(body, paddle_signature(body, at: now, secret: "other"), now: now)
    assert_not Paddle.valid_signature?(body, paddle_signature(body, at: now - 10.minutes), now: now)
    assert_not Paddle.valid_signature?(body, nil, now: now)
    assert_not Paddle.valid_signature?(body, "garbage", now: now)
    # During secret rotation Paddle sends two h1 values; either may match.
    rotated = "ts=#{now.to_i};h1=deadbeef;h1=#{good.split('h1=').last}"
    assert Paddle.valid_signature?(body, rotated, now: now)
  end

  test "creates a transaction with a one-off USD price tied to the payment" do
    payment = create_listing(name: "Kapra AI").payments.create!(amount: 2_000, kind: "claim")
    sent = nil
    ok = Net::HTTPCreated.new("1.1", "201", "Created")
    ok.instance_variable_set(:@read, true)
    ok.instance_variable_set(:@body, { data: { id: "txn_123", status: "ready" } }.to_json)
    stub_paddle(:send_request, ->(req) { sent = req; ok }) do
      txn = Paddle.create_transaction(payment, usd_cents: 715, checkout_url: "https://rankzy.test/payments/x")
      assert_equal "txn_123", txn["id"]
    end

    assert_equal "/transactions", sent.path
    assert_equal "Bearer pdl_test_key", sent["Authorization"]
    body = JSON.parse(sent.body)
    price = body["items"].first["price"]
    assert_equal({ "amount" => "715", "currency_code" => "USD" }, price["unit_price"])
    assert_match "Kapra AI", price["description"]
    assert_equal payment.token, body["custom_data"]["payment_token"]
    assert_equal "https://rankzy.test/payments/x", body["checkout"]["url"]
  end

  test "API errors raise Paddle::Error with Paddle's message" do
    bad = Net::HTTPBadRequest.new("1.1", "400", "Bad Request")
    bad.instance_variable_set(:@read, true)
    bad.instance_variable_set(:@body, '{"error":{"code":"bad_request"}}')
    stub_paddle(:send_request, ->(_req) { bad }) do
      error = assert_raises(Paddle::Error) { Paddle.fetch_transaction("txn_1") }
      assert_match "bad_request", error.message
    end
  end
end
