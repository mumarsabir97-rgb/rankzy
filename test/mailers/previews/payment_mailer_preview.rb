# Preview at http://localhost:3000/rails/mailers (development only). Needs at least one payment in the database
# (bin/rails demo:load adds some).
class PaymentMailerPreview < ActionMailer::Preview
  def received = PaymentMailer.with(payment: Payment.order(:id).last).received
  def approved = PaymentMailer.with(payment: Payment.approved.order(:id).last).approved
  def rejected = PaymentMailer.with(payment: Payment.order(:id).last).rejected
end
