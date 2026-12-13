# Emails to the listing's contact email as a payment moves along. Each is sent once, from the
# controller action that changes the payment, so demo data and tests never send real mail.
class PaymentMailer < ApplicationMailer
  before_action do
    @payment = params[:payment]
    @listing = @payment.listing
  end

  # The buyer entered their transaction ID.
  def received
    mail to: @listing.contact_email, subject: "We got your payment details (#{@payment.display_reference})"
  end

  # Money confirmed: the listing is live (or higher up).
  def approved
    @rank = @listing.rank
    subject = @payment.claim? ? "You're live on Rankzy at ##{@rank}" : "Raise confirmed: #{@listing.name} is now ##{@rank}"
    mail to: @listing.contact_email, subject: subject
  end

  def rejected
    mail to: @listing.contact_email, subject: "We couldn't confirm your payment (#{@payment.display_reference})"
  end
end
