class LeaderboardController < ApplicationController
  PER_PAGE = 50

  def index
    @board = params[:board] == "today" ? "today" : "all"
    @category = Listing::CATEGORIES.include?(params[:category]) ? params[:category] : nil
    @q = params[:q].to_s.squish.first(60).presence
    @page = [ params[:page].to_i, 1 ].max
    offset = (@page - 1) * PER_PAGE

    if @board == "today"
      load_today_board(offset)
    else
      load_all_time_board(offset)
    end

    @start_rank = offset + 1
    @total_pages = [ (@total_count.to_f / PER_PAGE).ceil, 1 ].max
    @all_totals = Listing.active_totals
    @show_claim_prices = @board == "all" && @category.nil? && @q.nil?

    @changes = Listing.rank_changes if @show_claim_prices
    @top = Listing.ranked.first
    @price_for_top = BidRules.min_for_rank(1, @all_totals)
    # Hero: spots a newcomer can pick, each with what it costs right now. Only ranks that exist (or the next free one).
    @spots = [ 1, 2, 3, 5, 10 ].select { |r| r <= @all_totals.size + 1 }.map { |r| [ r, BidRules.min_for_rank(r, @all_totals) ] }
    @today_top = rows_for(today_scope.group(:listing_id).order(today_order).limit(5).sum(:amount))
    @ticker = Payment.approved.includes(:listing).order(approved_at: :desc).limit(12)
    @current_ranks = Listing.ranked.pluck(:id).each_with_index.to_h { |id, i| [ id, i + 1 ] }
    # Search results show each listing's real place on the board, not its place in the results.
    @real_ranks = if @q
      @board == "today" ? today_scope.group(:listing_id).order(today_order).pluck(:listing_id).each_with_index.to_h { |id, i| [ id, i + 1 ] } : @current_ranks
    end
    @stats = {
      listings: Listing.active.count,
      raised: Payment.approved.sum(:amount),
      today: Payment.approved.where(approved_at: Time.zone.now.all_day).sum(:amount)
    }

    days = Visit.last_days(1).count >= Visit::QUIET_DAY ? 1 : 7
    visits = Visit.last_days(days)
    @traffic = { days: days, stats: Visit.summary(visits), map: TrafficMap.new(visits, view: "pk"),
                 cities: Visit.top_cities(visits, 3) }
  end

  private

  def load_all_time_board(offset)
    scope = Listing.active
    scope = scope.where(category: @category) if @category
    scope = scope.merge(search(@q)) if @q
    @total_count = scope.count
    @rows = scope.order(total_amount: :desc, activated_at: :asc, id: :asc)
                 .limit(PER_PAGE).offset(offset)
                 .map { |l| [ l, l.total_amount ] }
  end

  # Today = approved payments since midnight Pakistan time.
  def load_today_board(offset)
    scope = today_scope
    scope = scope.where(listings: { category: @category }) if @category
    scope = scope.merge(search(@q)) if @q

    @total_count = scope.distinct.count(:listing_id)
    @rows = rows_for(scope.group(:listing_id).order(today_order).limit(PER_PAGE).offset(offset).sum(:amount))
  end

  # Name, tagline, category or website contains the words, in any case. Every word must match somewhere.
  def search(q)
    t = Listing.arel_table
    q.split.first(5).reduce(Listing.all) do |scope, word|
      like = "%#{Listing.sanitize_sql_like(word)}%"
      scope.where(t[:name].matches(like).or(t[:tagline].matches(like)).or(t[:category].matches(like)).or(t[:url].matches(like)))
    end
  end

  def today_scope
    Payment.approved.where(approved_at: Time.zone.now.all_day)
           .joins(:listing).where(listings: { status: "active" })
  end

  def today_order
    Arel.sql("SUM(payments.amount) DESC, MIN(payments.approved_at) ASC")
  end

  def rows_for(sums)
    listings = Listing.where(id: sums.keys).index_by(&:id)
    sums.filter_map { |id, amount| [ listings[id], amount ] if listings[id] }
  end
end
