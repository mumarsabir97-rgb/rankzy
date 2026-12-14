module Admin
  class PaymentsController < BaseController
    STATUS_FILTERS = %w[submitted awaiting_payment approved rejected refunded].freeze

    def index
      @status = STATUS_FILTERS.include?(params[:status]) ? params[:status] : "submitted"
      @payments = Payment.includes(:listing).where(status: @status)
                         .order(%w[approved refunded].include?(@status) ? { approved_at: :desc } : { created_at: :asc })
                         .limit(200)
      @counts = Payment.group(:status).count
    end

    def approve
      payment = Payment.find(params[:id])
      payment.approve!(note: params[:note])
      PaymentMailer.with(payment: payment).approved.deliver_later
      redirect_to admin_payments_path(status: params[:return_status]),
                  notice: "Approved #{BidRules.pkr(payment.amount)} for #{payment.listing.name}."
    rescue Payment::InvalidTransition => e
      redirect_to admin_payments_path, alert: e.message
    end

    def reject
      payment = Payment.find(params[:id])
      payment.reject!(note: params[:note])
      PaymentMailer.with(payment: payment).rejected.deliver_later
      redirect_to admin_payments_path(status: params[:return_status]), notice: "Rejected payment for #{payment.listing.name}."
    rescue Payment::InvalidTransition => e
      redirect_to admin_payments_path, alert: e.message
    end
  end
end
