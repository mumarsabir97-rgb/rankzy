module PaddleTestHelper
  PADDLE_ENV = {
    "PADDLE_ENV" => "sandbox", "PADDLE_API_KEY" => "pdl_test_key", "PADDLE_CLIENT_TOKEN" => "test_client_token",
    "PADDLE_WEBHOOK_SECRET" => "pdl_ntfset_secret", "PADDLE_PKR_PER_USD" => "280"
  }.freeze

  def enable_paddle
    @saved_paddle_env = PADDLE_ENV.keys.to_h { |k| [ k, ENV[k] ] }
    ENV.update(PADDLE_ENV)
  end

  def restore_paddle
    @saved_paddle_env&.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
  end

  # Swaps one of Paddle's methods for the block, then puts it back.
  def stub_paddle(name, impl)
    original = Paddle.method(name)
    Paddle.define_singleton_method(name, &impl)
    yield
  ensure
    Paddle.define_singleton_method(name, original)
  end

  def paddle_signature(body, at: Time.current, secret: PADDLE_ENV["PADDLE_WEBHOOK_SECRET"])
    "ts=#{at.to_i};h1=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "#{at.to_i}:#{body}")}"
  end

  def paddle_transaction(payment, id: "txn_01abc", status: "completed", subtotal: "715")
    { "id" => id, "status" => status, "custom_data" => { "payment_token" => payment.token },
      "details" => { "totals" => { "subtotal" => subtotal } } }
  end
end
