# Card payments through Paddle Billing (https://developer.paddle.com). Bids stay in rupees; Paddle
# charges the USD equivalent at a fixed rate you set. Card checkout is shown only when all of these are set:
#
#   PADDLE_ENV             "sandbox" (default) or "production"
#   PADDLE_API_KEY         Server-side API key (Developer tools > Authentication)
#   PADDLE_CLIENT_TOKEN    Client-side token for Paddle.js (same page)
#   PADDLE_WEBHOOK_SECRET  Secret key of the notification destination pointing at /webhooks/paddle
#   PADDLE_PKR_PER_USD     Rupees per US dollar, e.g. 280. Card prices are rupees / this, rounded up to the cent.
require "net/http"
require "json"
require "openssl"

module Paddle
  class Error < StandardError; end

  # Paddle's statuses for a transaction whose money has been collected.
  PAID_STATUSES = %w[paid completed].freeze
  # How old a webhook signature may be before we refuse it (replay protection).
  SIGNATURE_TOLERANCE = 5.minutes

  module_function

  def enabled?
    %w[PADDLE_API_KEY PADDLE_CLIENT_TOKEN PADDLE_WEBHOOK_SECRET].all? { |k| ENV[k].present? } && pkr_per_usd.positive?
  end

  def sandbox?
    ENV["PADDLE_ENV"].to_s != "production"
  end

  def client_token = ENV["PADDLE_CLIENT_TOKEN"]
  def webhook_secret = ENV["PADDLE_WEBHOOK_SECRET"]

  def api_base
    URI(sandbox? ? "https://sandbox-api.paddle.com" : "https://api.paddle.com")
  end

  def pkr_per_usd
    BigDecimal(ENV["PADDLE_PKR_PER_USD"].to_s)
  rescue ArgumentError
    BigDecimal(0)
  end

  # Rupees to US cents, rounded up so a card payment never comes in under the bid.
  def usd_cents_for(pkr)
    (BigDecimal(pkr) * 100 / pkr_per_usd).ceil
  end

  def format_usd(cents)
    format("$%.2f", cents / 100.0)
  end

  # Creates a ready-to-pay transaction for this payment, priced on the fly (no catalog product needed).
  # Returns the transaction's data hash.
  def create_transaction(payment, usd_cents:, checkout_url:)
    listing = payment.listing
    label = payment.claim? ? "Rankzy listing" : "Rankzy raise"
    body = {
      items: [ {
        quantity: 1,
        price: {
          name: "#{label}: #{BidRules.pkr(payment.amount)}",
          description: "#{label} for #{listing.name} (#{BidRules.pkr(payment.amount)}, ref #{payment.display_reference})",
          unit_price: { amount: usd_cents.to_s, currency_code: "USD" },
          product: { name: label, tax_category: "standard" }
        }
      } ],
      custom_data: { payment_token: payment.token, payment_id: payment.id }
    }
    # Where Paddle's own links for this transaction lead. Optional (the overlay opens from the id), and Paddle
    # wants an https page on an approved domain, so plain-http development hosts are left out.
    body[:checkout] = { url: checkout_url } if checkout_url.to_s.start_with?("https://")
    request(Net::HTTP::Post, "/transactions", body)
  end

  def fetch_transaction(id)
    request(Net::HTTP::Get, "/transactions/#{URI.encode_uri_component(id)}")
  end

  def request(klass, path, body = nil)
    req = klass.new(api_base.merge(path))
    req["Authorization"] = "Bearer #{ENV.fetch('PADDLE_API_KEY')}"
    req["Content-Type"] = "application/json"
    req["Paddle-Version"] = "1"
    req.body = JSON.generate(body) if body

    res = send_request(req)
    raise Error, "Paddle #{klass::METHOD} #{path} failed (#{res.code}): #{res.body}" unless res.is_a?(Net::HTTPSuccess)

    JSON.parse(res.body).fetch("data")
  rescue SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, JSON::ParserError, KeyError => e
    raise Error, "Paddle #{path}: #{e.class}: #{e.message}"
  end

  # Separate so tests can replace it.
  def send_request(req)
    Net::HTTP.start(api_base.host, api_base.port, use_ssl: true, open_timeout: 10, read_timeout: 20) do |http|
      http.request(req)
    end
  end

  # Checks the Paddle-Signature header ("ts=1671552777;h1=abc...") against the raw request body.
  # https://developer.paddle.com/webhooks/signature-verification
  def valid_signature?(raw_body, header, secret: webhook_secret, now: Time.current)
    return false if header.blank? || secret.blank?

    parts = header.split(";").filter_map { |pair| pair.split("=", 2) if pair.include?("=") }
    ts = parts.find { |k, _| k == "ts" }&.last
    signatures = parts.select { |k, _| k == "h1" }.map(&:last)
    return false if ts.blank? || signatures.empty? || (now.to_i - ts.to_i).abs > SIGNATURE_TOLERANCE

    expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{ts}:#{raw_body}")
    signatures.any? { |sig| ActiveSupport::SecurityUtils.secure_compare(sig, expected) }
  end

  def paid?(transaction)
    PAID_STATUSES.include?(transaction["status"])
  end
end
