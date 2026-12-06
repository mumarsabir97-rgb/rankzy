require "digest"

class Visit < ApplicationRecord
  BOT_PATTERN = /bot|crawl|spider|slurp|preview|monitor|curl|wget|python|httpclient|headless|lighthouse|facebookexternalhit/i
  ONLINE_WINDOW = 5.minutes
  # Small numbers read as "nobody's here", so they are not shown publicly:
  ONLINE_MIN = 5            # hide "N online" below this
  QUIET_DAY = 100           # homepage shows the last 7 days instead of today below this

  scope :last_days, ->(days) { where(day: (Time.zone.today - (days - 1))..Time.zone.today) }
  scope :online, -> { where(updated_at: ONLINE_WINDOW.ago..) }

  def self.trackable?(request)
    agent = request.user_agent.to_s
    agent.present? && !agent.match?(BOT_PATTERN)
  end

  # Counts a page view. The first view of the day creates the row; later ones bump views.
  def self.record(request, location = {})
    now = Time.current
    day = now.to_date
    visitor = Digest::SHA256.hexdigest([ Rails.application.secret_key_base, day, request.remote_ip, request.user_agent ].join("|"))[0, 32]

    upsert({ day: day, visitor_hash: visitor, views: 1, created_at: now, updated_at: now, **location },
           unique_by: %i[day visitor_hash], record_timestamps: false,
           on_duplicate: Arel.sql("views = visits.views + 1, updated_at = EXCLUDED.updated_at"))
  end

  def self.summary(scope)
    { visitors: scope.count, views: scope.sum(:views), online: online.count,
      countries: scope.where.not(country: nil).distinct.count(:country) }
  end

  def self.top_countries(scope, limit = 8)
    scope.where.not(country: nil).group(:country).order(Arel.sql("COUNT(*) DESC")).limit(limit).count
  end

  def self.top_cities(scope, limit = 8)
    scope.where.not(city: nil).group(:city, :country).order(Arel.sql("COUNT(*) DESC")).limit(limit).count
  end
end
