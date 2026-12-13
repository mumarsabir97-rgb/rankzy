# Owners manage their listing through a private link (no accounts needed).
class ManageController < ApplicationController
  before_action :set_listing

  def show
    @new_total = Integer(params[:new_total].to_s, exception: false)
    load_page
  end

  def raise_bid
    if (open = @listing.open_payment)
      redirect_to payment_path(open), alert: "You already have a payment in progress. Finish or wait for it first."
      return
    end

    @new_total = Integer(params[:new_total].to_s.delete(",").strip, exception: false)
    payment, @error = @listing.start_raise(@new_total)

    if payment
      redirect_to payment_path(payment)
    else
      load_page
      render :show, status: :unprocessable_entity
    end
  end

  private

  # Opening the manage link also makes this browser remember the listing.
  def set_listing
    @listing = Listing.find_by!(manage_token: params[:token])
    remember_listing(@listing)
  end

  def load_page
    @rank = @listing.rank
    @other_totals = Listing.active_totals(except: @listing.id)
    @new_total = nil unless @new_total.is_a?(Integer) && @new_total > @listing.total_amount
    @new_total ||= [ @listing.total_amount + BidRules::MIN_RAISE, BidRules::MIN_CLAIM ].max
    @payments = @listing.payments.order(created_at: :desc)
    @open_payment = @listing.open_payment
  end
end
