class ApplicationMailer < ActionMailer::Base
  # Resend only sends from a domain you've verified there. onboarding@resend.dev works for testing,
  # but only to the email address of your own Resend account.
  default from: -> { ENV["MAIL_FROM"].presence || "Rankzy <onboarding@resend.dev>" },
          reply_to: -> { ENV["MAIL_REPLY_TO"].presence }

  helper ApplicationHelper
  layout "mailer"
end
