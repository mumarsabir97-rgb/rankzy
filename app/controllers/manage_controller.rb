# Owners manage their listing through a private link (no accounts needed).
class ManageController < ApplicationController
  before_action :set_listing

  def show
    load_page
  end

  def raise_bid
    if @listing.hidden?
      redirect_to manage_path(@listing.manage_token), alert: "This listing has been hidden by a moderator."
      return
    end

    if (open = @listing.open_payment)
      redirect_to payment_path(open), alert: "You already have a payment in progress. Finish or wait for it first."
      return
    end

    @new_total = Integer(params[:new_total].to_s.delete(",").strip, exception: false)
    other_totals = Listing.active_totals(except: @listing.id)
    rule = BidRules.validate(new_total: @new_total, current_total: @listing.total_amount, other_totals: other_totals)

    if rule.ok?
      payment = @listing.payments.create!(
        amount: @new_total - @listing.total_amount,
        kind: @listing.total_amount.zero? ? "claim" : "topup"
      )
      redirect_to payment_path(payment)
    else
      @error = rule.error
      load_page
      render :show, status: :unprocessable_entity
    end
  end

  private

  def set_listing
    @listing = Listing.find_by!(manage_token: params[:token])
  end

  def load_page
    @rank = @listing.rank
    @other_totals = Listing.active_totals(except: @listing.id)
    @new_total ||= [ @listing.total_amount + BidRules::MIN_RAISE, BidRules::MIN_CLAIM ].max
    @payments = @listing.payments.order(created_at: :desc)
    @open_payment = @listing.open_payment
  end
end
