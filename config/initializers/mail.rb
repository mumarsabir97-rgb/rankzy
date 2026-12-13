# Emails go out through Resend's HTTPS API (https://resend.com/docs/api-reference/emails/send-email).
# Not SMTP: Railway blocks outgoing SMTP ports on its Free, Trial and Hobby plans.
#
#   RESEND_API_KEY  API key from resend.com. Without it, no email is sent.
#   MAIL_FROM       Sender on a domain verified in Resend, e.g. "Rankzy <no-reply@rankzy.live>"
#   MAIL_REPLY_TO   Optional: where replies go, e.g. your support inbox
#   APP_HOST        Public host for links in emails, e.g. rankzy.live
#
# In development, without RESEND_API_KEY, emails are written to tmp/mails/ instead of being sent.
require "net/http"
require "json"

class ResendDelivery
  class Error < StandardError; end

  ENDPOINT = URI("https://api.resend.com/emails")

  attr_accessor :settings

  def initialize(settings)
    @settings = settings
  end

  def deliver!(mail)
    request = Net::HTTP::Post.new(ENDPOINT)
    request["Authorization"] = "Bearer #{settings.fetch(:api_key)}"
    request["Content-Type"] = "application/json"
    request.body = JSON.generate(self.class.payload(mail))

    response = post(request)
    raise Error, "Resend rejected the email (#{response.code}): #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    Rails.logger.info("Resend accepted email to #{Array(mail.to).size} recipient(s): #{response.body}")
    response
  end

  def post(request)
    Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: true, open_timeout: 10, read_timeout: 15) do |http|
      http.request(request)
    end
  end

  def self.payload(mail)
    html = mail.html_part || (mail if mail.mime_type == "text/html")
    text = mail.text_part || (mail if mail.mime_type.nil? || mail.mime_type == "text/plain")
    {
      from: mail[:from].to_s,
      to: Array(mail.to),
      reply_to: mail.reply_to.presence,
      subject: mail.subject,
      html: html && utf8(html.body.decoded),
      text: text && utf8(text.body.decoded)
    }.compact
  end

  def self.utf8(string)
    string.dup.force_encoding(Encoding::UTF_8)
  end
end

# Registered on load, so ActionMailer::Base isn't loaded before the settings below are applied.
ActiveSupport.on_load(:action_mailer) do
  add_delivery_method :resend, ResendDelivery, api_key: ENV["RESEND_API_KEY"].presence
end

Rails.application.configure do
  next if Rails.env.test?

  api_key = ENV["RESEND_API_KEY"].presence

  if api_key
    config.action_mailer.delivery_method = :resend
    config.action_mailer.raise_delivery_errors = true
  elsif Rails.env.development?
    config.action_mailer.delivery_method = :file
    config.action_mailer.file_settings = { location: Rails.root.join("tmp/mails") }
  else
    # Production without a key: the site keeps working, emails are skipped.
    config.action_mailer.perform_deliveries = false
    Rails.logger&.warn("RESEND_API_KEY is not set: emails are switched off")
  end

  host = ENV["APP_HOST"].presence || (Rails.env.production? ? nil : "localhost:3000")
  protocol = Rails.env.production? ? "https" : "http"
  config.action_mailer.default_url_options = { host: host, protocol: protocol }.compact
end
