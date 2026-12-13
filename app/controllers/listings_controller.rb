class ListingsController < ApplicationController
  rate_limit to: 10, within: 1.hour, only: %i[create raise_existing], with: -> {
    redirect_to new_listing_path, alert: "Too many attempts. Please try again in a while."
  }
  rate_limit to: 60, within: 1.hour, only: :lookup, name: "lookup", with: -> { head :too_many_requests }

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
    @rank_wanted = Integer(params[:rank].to_s, exception: false)
    @mine = owned_listings.active.order(total_amount: :desc).first(3)
  end

  def create
    @listing = Listing.new(listing_params)
    @other_totals = Listing.active_totals
    @amount = params[:amount].to_s.delete(",").strip
    amount = Integer(@amount, exception: false)

    # Already on the board with this website and email: offer to pay only the difference.
    if (@existing = Listing.owned_by(url: @listing.url, email: @listing.contact_email))
      # The form already switched to "pay the difference" after the live lookup: go straight to payment.
      if params[:raise_existing] == "1"
        payment, error = @existing.start_raise(amount)
        return redirect_to(payment_path(payment)) if payment
        show_existing(amount, error: error)
      else
        show_existing(amount)
      end
      return
    end

    rule = BidRules.validate(new_total: amount, other_totals: @other_totals)
    listing_ok = @listing.valid?
    @listing.errors.add(:base, rule.error) unless rule.ok?

    if listing_ok && rule.ok?
      payment = nil
      Listing.transaction do
        @listing.save!
        payment = @listing.payments.create!(amount: amount, kind: "claim")
      end
      remember_listing(@listing)
      redirect_to payment_path(payment)
    else
      @amount = amount || BidRules::MIN_CLAIM
      @mine = []
      render :new, status: :unprocessable_entity
    end
  end

  # The "pay only the difference" button for a listing matched by website + email.
  # Checked again here, since the form can be edited.
  def raise_existing
    @existing = Listing.owned_by(url: params[:url], email: params[:contact_email])
    unless @existing
      redirect_to new_listing_path, alert: "We couldn't find that listing. Please fill in the form again."
      return
    end

    new_total = Integer(params[:new_total].to_s.delete(",").strip, exception: false)
    payment, error = @existing.start_raise(new_total)
    if payment
      redirect_to payment_path(payment)
    else
      show_existing(new_total, error: error)
    end
  end

  # Live check from the claim form: once website + email are filled in, is this already on the board?
  # Answers only with what the leaderboard shows anyway (name, rank, total), and only for a full match.
  def lookup
    listing = Listing.owned_by(url: params[:url], email: params[:email])
    return render(json: { match: false }) unless listing

    others = Listing.active_totals(except: listing.id)
    rank_wanted = Integer(params[:rank].to_s, exception: false)
    render json: {
      match: true,
      name: listing.name,
      rank: listing.rank,
      total: listing.total_amount,
      min_total: [ listing.total_amount + BidRules::MIN_RAISE, BidRules::MIN_CLAIM ].max,
      rank_total: (BidRules.min_for_rank(rank_wanted, others) if rank_wanted),
      others: others.first(1000),
      pending: listing.open_payment.present?
    }
  end

  def show
    @listing = Listing.active.find_by!(slug: params[:slug])
    @rank = @listing.rank
    total = @listing.total_amount
    others = Listing.active_totals(except: @listing.id)

    # Where it stands: the totals just above and below it (others is high to low, without this listing).
    @above_total = others[@rank - 2] if @rank > 1
    @below_total = others[@rank - 1]
    # What a newcomer would pay to take this spot.
    @claim_price = BidRules.min_for_rank(@rank, Listing.active_totals)

    # The owner (recognised by this browser) gets "boost" prices: new totals, paid as the difference.
    @owner = owns_listing?(@listing)
    if @owner && @rank > 1
      floor = total + BidRules::MIN_RAISE
      @boost_total = [ @listing.total_for_rank(@rank - 1), floor ].max
      @top_total = [ @listing.total_for_rank(1), floor ].max if @rank > 2
    end

    @neighbours = Listing.ranked.offset([ @rank - 2, 0 ].max).limit(3).to_a

    # Newest first, each with the total it brought the listing to.
    running = total
    @history = @listing.payments.approved.order(approved_at: :desc, id: :desc).limit(20).map do |p|
      row = [ p, running ]
      running -= p.amount
      row
    end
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

  def show_existing(new_total, error: nil)
    @error = error
    @existing_rank = @existing.rank
    @existing_others = Listing.active_totals(except: @existing.id)
    floor = @existing.total_amount + BidRules::MIN_RAISE
    @new_total = new_total.is_a?(Integer) && new_total >= floor ? new_total : [ floor, BidRules::MIN_CLAIM ].max
    render :existing, status: (error ? :unprocessable_entity : :ok)
  end

  def listing_params
    params.require(:listing).permit(:name, :tagline, :url, :category, :contact_email, :contact_phone)
  end
end
