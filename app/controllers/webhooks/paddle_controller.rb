# Paddle notifications (https://developer.paddle.com/webhooks/overview). In Paddle, add a notification
# destination for https://<your host>/webhooks/paddle with the events transaction.paid and transaction.completed,
# plus adjustment.created and adjustment.updated, and put its secret key in PADDLE_WEBHOOK_SECRET.
#
# A paid transaction approves its payment, exactly like the admin Approve button. An approved refund or
# chargeback (an "adjustment") takes that money back off the listing. Paddle retries anything
# that isn't a 2xx, so a payment we can't settle is logged for a human and still answered with 200.
module Webhooks
  class PaddleController < ActionController::Base
    skip_forgery_protection

    PAID_EVENTS = %w[transaction.paid transaction.completed].freeze
    ADJUSTMENT_EVENTS = %w[adjustment.created adjustment.updated].freeze

    def create
      raw = request.raw_post
      return head :unauthorized unless Paddle.valid_signature?(raw, request.headers["Paddle-Signature"])

      event = JSON.parse(raw)
      settle(event["data"]) if PAID_EVENTS.include?(event["event_type"])
      adjust(event["data"]) if ADJUSTMENT_EVENTS.include?(event["event_type"])
      head :ok
    rescue JSON::ParserError
      head :bad_request
    end

    private

    def settle(txn)
      payment = Payment.includes(:listing).find_by(token: txn.dig("custom_data", "payment_token").to_s)
      return Rails.logger.warn("Paddle #{txn['id']}: no payment matches its custom_data") unless payment

      PaymentMailer.with(payment: payment).approved.deliver_later if payment.approve_card!(txn)
    rescue Payment::InvalidTransition, KeyError => e
      # E.g. paid by card after the same payment was settled by Raast: refund one of them in Paddle.
      Rails.logger.error("Paddle #{txn['id']} for payment #{payment&.id} needs a look: #{e.message}")
    end

    def adjust(adjustment)
      payment = Payment.includes(:listing).find_by(paddle_transaction_id: adjustment["transaction_id"].to_s)
      return Rails.logger.warn("Paddle adjustment #{adjustment['id']}: no payment for #{adjustment['transaction_id']}") unless payment

      if (refund = payment.apply_paddle_adjustment!(adjustment))
        Rails.logger.info("Paddle #{refund.action} #{adjustment['id']}: #{BidRules.pkr(refund.amount)} on payment #{payment.id}")
      end
    rescue KeyError, ActiveRecord::RecordInvalid => e
      Rails.logger.error("Paddle adjustment #{adjustment['id']} for payment #{payment&.id} needs a look: #{e.message}")
    end
  end
end
