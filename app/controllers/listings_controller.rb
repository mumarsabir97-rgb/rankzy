class ListingsController < ApplicationController
  rate_limit to: 10, within: 1.hour, only: :create, with: -> {
    redirect_to new_listing_path, alert: "Too many attempts. Please try again in a while."
  }

  def new
    @listing = Listing.new(category: params[:category].presence_in(Listing::CATEGORIES),
                           url: params[:url].to_s.strip.first(300).presence)
    @other_totals = Listing.active_totals
    requested = Integer(params[:amount].to_s.delete(", "), exception: false)
    @amount =
      if requested && requested >= BidRules::MIN_CLAIM then requested
      elsif params[:rank].present? then BidRules.min_for_rank(params[:rank], @other_totals)
      else BidRules::MIN_CLAIM
      end
  end

  def create
    @listing = Listing.new(listing_params)
    @other_totals = Listing.active_totals
    @amount = params[:amount].to_s.delete(",").strip
    amount = Integer(@amount, exception: false)

    rule = BidRules.validate(new_total: amount, other_totals: @other_totals)
    listing_ok = @listing.valid?
    @listing.errors.add(:base, rule.error) unless rule.ok?

    if listing_ok && rule.ok?
      payment = nil
      Listing.transaction do
        @listing.save!
        payment = @listing.payments.create!(amount: amount, kind: "claim")
      end
      redirect_to payment_path(payment)
    else
      @amount = amount || BidRules::MIN_CLAIM
      render :new, status: :unprocessable_entity
    end
  end

  def show
    @listing = Listing.active.find_by!(slug: params[:slug])
    @rank = @listing.rank
    @history = @listing.payments.approved.order(approved_at: :desc).limit(20)
  end

  # Outbound click: counts the visit, then sends people to the product.
  def go
    listing = Listing.active.find_by!(slug: params[:slug])
    Listing.update_counters(listing.id, clicks_count: 1)

    uri = URI.parse(listing.url)
    uri.query = "utm_source=rankzy"
    redirect_to uri.to_s, allow_other_host: true
  end

  private

  def listing_params
    params.require(:listing).permit(:name, :tagline, :url, :category, :contact_email, :contact_phone)
  end
end
