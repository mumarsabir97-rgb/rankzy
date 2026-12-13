# Numbers for the admin analytics page: traffic, money and listings over a time range,
# each compared with the range just before it. Days are Pakistan days (config.time_zone).
class AdminStats
  RANGES = { "today" => [ 1, "Today" ], "7d" => [ 7, "7 days" ], "30d" => [ 30, "30 days" ], "90d" => [ 90, "90 days" ] }.freeze
  MIN_CHART_DAYS = 14 # "Today" alone is one bar, so charts show at least two weeks

  attr_reader :days, :from, :to

  def initialize(range)
    @days = RANGES.fetch(range).first
    @to = Time.zone.today
    @from = @to - (@days - 1)
  end

  def period = from..to
  def previous_period = (from - days)..(from - 1)
  def chart_days = ((to - ([ days, MIN_CHART_DAYS ].max - 1))..to).to_a

  # ---- Traffic

  def visitors(p = period) = Visit.where(day: p).count
  def views(p = period) = Visit.where(day: p).sum(:views)
  def online_now = Visit.online.count
  def top_countries = Visit.top_countries(Visit.where(day: period), 10)
  def top_cities = Visit.top_cities(Visit.where(day: period), 10)

  def daily_visitors = fill(Visit.where(day: chart_days.first..to).group(:day).count)

  # ---- Money

  def revenue(p = period) = approved_in(p).sum(:amount)
  def approved_count(p = period) = approved_in(p).count

  def average_payment
    n = approved_count
    n.zero? ? 0 : revenue / n
  end

  def daily_revenue
    fill(approved_in(chart_days.first..to).pluck(:approved_at, :amount)
           .each_with_object(Hash.new(0)) { |(at, amount), h| h[at.to_date] += amount })
  end

  # Waiting for an admin right now, whatever the range.
  def awaiting_review = Payment.submitted.pick(Arel.sql("COUNT(*), COALESCE(SUM(amount), 0)"))

  # Payments started in the range, by where they ended up.
  def payment_outcomes = Payment.where(created_at: times(period)).group(:status).count

  def revenue_by_method = approved_in(period).group(:pay_method).order(Arel.sql("SUM(amount) DESC")).sum(:amount)
  def revenue_by_kind = approved_in(period).group(:kind).sum(:amount)

  def revenue_by_category
    approved_in(period).joins(:listing).group("listings.category").order(Arel.sql("SUM(payments.amount) DESC")).sum(:amount)
  end

  def top_payers(limit = 8)
    approved_in(period).joins(:listing).group("listings.id", "listings.name")
                       .order(Arel.sql("SUM(payments.amount) DESC")).limit(limit).sum(:amount)
  end

  # ---- Listings

  def new_listings(p = period) = Listing.where(created_at: times(p)).count
  def activated_listings(p = period) = Listing.where(activated_at: times(p)).count
  def listing_counts = Listing.group(:status).count
  def daily_new_listings = fill(Listing.where(created_at: times(chart_days.first..to)).pluck(:created_at).map(&:to_date).tally)

  # Clicks are only counted as a running total per listing, so this is all time.
  def total_clicks = Listing.sum(:clicks_count)
  def top_clicked(limit = 8) = Listing.where(clicks_count: 1..).order(clicks_count: :desc).limit(limit).pluck(:name, :clicks_count)

  # Visitors in the range -> listings started in it -> of those, ones that sent payment proof -> ones now live.
  # Each step is a subset of the one before (raises on older listings are left out).
  def funnel
    started = Listing.where(created_at: times(period))
    [ [ "Visitors", visitors ],
      [ "Listings started", started.count ],
      [ "Sent payment proof", started.where(id: Payment.where.not(submitted_at: nil).select(:listing_id)).count ],
      [ "Went live", started.where.not(activated_at: nil).count ] ]
  end

  # Percent change from the previous range; nil when there is nothing to compare with.
  def self.change(now, before)
    return nil if before.to_i.zero?

    ((now - before) * 100.0 / before).round
  end

  private

  def approved_in(p) = Payment.approved.where(approved_at: times(p))
  def times(p) = p.first.beginning_of_day..p.last.end_of_day
  def fill(by_day) = chart_days.map { |d| [ d, by_day.fetch(d, 0) ] }
end
