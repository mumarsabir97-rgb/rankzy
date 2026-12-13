class PaymentsController < ApplicationController
  rate_limit to: 20, within: 1.hour, only: :update, with: -> {
    redirect_to payment_path(params[:token]), alert: "Too many attempts. Please try again in a while."
  }

  before_action :set_payment

  def show
  end

  def update
    if @payment.submit_proof(proof_params)
      PaymentMailer.with(payment: @payment).received.deliver_later
      redirect_to payment_path(@payment), notice: "Thanks! We'll verify your payment and put your listing live shortly."
    else
      flash.now[:alert] = "Please fix the problems below." if @payment.errors.any?
      render :show, status: :unprocessable_entity
    end
  end

  private

  def set_payment
    @payment = Payment.includes(:listing).find_by!(token: params[:token])
    @listing = @payment.listing
  end

  def proof_params
    params.require(:payment).permit(:pay_method, :reference, :payer_name)
  end
end
