class PaymentsController < ApplicationController
  rate_limit to: 20, within: 1.hour, only: :update, with: -> {
    redirect_to payment_path(params[:token]), alert: "Too many attempts. Please try again in a while."
  }
  rate_limit to: 10, within: 1.hour, only: :card, with: -> {
    redirect_to payment_path(params[:token]), alert: "Too many card attempts. Please try again in a while."
  }

  before_action :set_payment

  def show
    # Back from Paddle's checkout: ask Paddle directly instead of waiting for the webhook.
    confirm_card_payment if params[:card] == "done"
    @open_checkout = Paddle.enabled? && @payment.awaiting_payment? &&
                     @payment.paddle_transaction_id.present? && params[:checkout] == @payment.paddle_transaction_id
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

  # "Pay by card": a fresh Paddle transaction for this payment, then back here to open the checkout over the page.
  def card
    unless Paddle.enabled? && @payment.awaiting_payment?
      return redirect_to payment_path(@payment), alert: "Card payment isn't available for this payment."
    end

    usd_cents = Paddle.usd_cents_for(@payment.amount)
    txn = Paddle.create_transaction(@payment, usd_cents: usd_cents, checkout_url: payment_url(@payment))
    @payment.update!(paddle_transaction_id: txn.fetch("id"), usd_cents: usd_cents)
    redirect_to payment_path(@payment, checkout: txn["id"])
  rescue Paddle::Error, KeyError => e
    Rails.logger.error("Paddle checkout for payment #{@payment.id} failed: #{e.message}")
    redirect_to payment_path(@payment), alert: "Card checkout is unavailable right now. Please try again, or pay by Raast, JazzCash, Easypaisa or bank."
  end

  private

  def set_payment
    @payment = Payment.includes(:listing).find_by!(token: params[:token])
    @listing = @payment.listing
  end

  def confirm_card_payment
    return unless Paddle.enabled? && @payment.paddle_transaction_id.present?
    return unless @payment.awaiting_payment? || @payment.submitted?

    txn = Paddle.fetch_transaction(@payment.paddle_transaction_id)
    if Paddle.paid?(txn) && @payment.approve_card!(txn)
      PaymentMailer.with(payment: @payment).approved.deliver_later
      @listing.reload
    end
  rescue Paddle::Error, Payment::InvalidTransition => e
    Rails.logger.warn("Could not confirm card payment #{@payment.id} on return: #{e.message}")
  end

  def proof_params
    params.require(:payment).permit(:pay_method, :reference, :payer_name)
  end
end
