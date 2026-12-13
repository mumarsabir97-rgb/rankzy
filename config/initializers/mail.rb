# Emails go out through Resend's SMTP server (https://resend.com/docs/send-with-smtp).
#
#   RESEND_API_KEY  API key from resend.com (the SMTP password). Without it, no email is sent.
#   MAIL_FROM       Sender on a domain verified in Resend, e.g. "Rankzy <no-reply@yourdomain.pk>"
#   MAIL_REPLY_TO   Optional: where replies go, e.g. your support inbox
#   APP_HOST        Public host for links in emails, e.g. yourdomain.pk
#
# In development, without RESEND_API_KEY, emails are written to tmp/mails/ instead of being sent.
Rails.application.configure do
  next if Rails.env.test?

  api_key = ENV["RESEND_API_KEY"].presence

  if api_key
    config.action_mailer.delivery_method = :smtp
    config.action_mailer.smtp_settings = {
      address: "smtp.resend.com",
      port: 465,
      tls: true,
      user_name: "resend",
      password: api_key,
      authentication: :plain,
      open_timeout: 10,
      read_timeout: 10
    }
    config.action_mailer.raise_delivery_errors = true
  elsif Rails.env.development?
    config.action_mailer.delivery_method = :file
    config.action_mailer.file_settings = { location: Rails.root.join("tmp/mails") }
  else
    # Production without a key: the site keeps working, emails are skipped.
    config.action_mailer.perform_deliveries = false
  end

  host = ENV["APP_HOST"].presence || (Rails.env.production? ? nil : "localhost:3000")
  protocol = Rails.env.production? ? "https" : "http"
  config.action_mailer.default_url_options = { host: host, protocol: protocol }.compact
end
