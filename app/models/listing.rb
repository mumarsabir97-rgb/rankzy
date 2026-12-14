class Listing < ApplicationRecord
  CATEGORIES = [
    "AI", "Developer", "SaaS", "E-commerce", "Fintech", "Education", "Health",
    "Food & Delivery", "Real Estate", "Travel", "Marketing", "Design", "Freelancing",
    "Fashion", "Gaming", "Media", "Jobs", "Services", "Creator", "Other"
  ].freeze

  enum :status, { pending: "pending", active: "active", hidden: "hidden" }, default: "pending"

  has_many :payments, dependent: :destroy
  has_one :logo, class_name: "ListingLogo", dependent: :delete
  has_secure_token :manage_token, length: 32

  before_validation :normalize_url
  before_validation :assign_slug, on: :create
  after_create_commit { FetchLogoJob.perform_later(id) }

  validates :name, presence: true, length: { maximum: 60 }
  validates :tagline, presence: true, length: { maximum: 120 }
  validates :url, presence: true
  validates :category, inclusion: { in: CATEGORIES, message: "must be picked from the list" }
  validates :contact_email, format: { with: URI::MailTo::EMAIL_REGEXP, message: "doesn't look right" }
  validates :contact_phone, format: { with: /\A\+?[0-9][0-9 -]{8,15}\z/, message: "doesn't look right" }, allow_blank: true
  validate :url_was_valid
  validate :url_not_already_listed, on: :create

  # Field names as people see them in error messages ("Website is already…", not "Url is already…").
  FIELD_NAMES = { "url" => "Website", "contact_email" => "Email", "contact_phone" => "Phone" }.freeze

  def self.human_attribute_name(attr, options = {})
    FIELD_NAMES.fetch(attr.to_s) { super }
  end

  scope :ranked, -> { active.order(total_amount: :desc, activated_at: :asc, id: :asc) }

  def self.active_totals(except: nil)
    scope = active
    scope = scope.where.not(id: except) if except
    scope.order(total_amount: :desc).pluck(:total_amount)
  end

  # How long a listing shows NEW instead of an arrow, so one listed just before midnight isn't shown
  # climbing from last place.
  NEW_FOR = 24.hours

  # Rank movement since midnight (PKT), keyed by listing id: { from: rank at midnight, to: rank now },
  # or :new for a listing that went live in the last NEW_FOR. Midnight ranks are rebuilt by taking today's
  # approved payments off each total, so no snapshots or scheduled jobs are needed.
  def self.rank_changes
    today = Payment.approved.where(approved_at: Time.zone.now.all_day).group(:listing_id).sum(:amount)
    rows = active.pluck(:id, :total_amount, :activated_at)
    order = ->(list) { list.sort_by { |id, total, at| [ -total, at.to_f, id ] }.each_with_index.to_h { |(id, *), i| [ id, i + 1 ] } }

    now = order.call(rows)
    before = order.call(rows.map { |id, total, at| [ id, total - today.fetch(id, 0), at ] }.select { |_, total, _| total.positive? })
    fresh = NEW_FOR.ago
    went_live = rows.to_h { |id, _, at| [ id, at ] }
    now.to_h do |id, rank|
      new = before[id].nil? || went_live[id].nil? || went_live[id] > fresh
      [ id, new ? :new : { from: before[id], to: rank } ]
    end
  end

  def to_param
    slug
  end

  def rank
    return nil unless active?

    Listing.active.where(
      "total_amount > :t OR (total_amount = :t AND (activated_at < :a OR (activated_at = :a AND id < :id)))",
      t: total_amount, a: activated_at, id: id
    ).count + 1
  end

  # The live listing for this website, if the email also matches the one it was listed with.
  # Both are needed: an email alone is easy to guess (info@company.pk).
  def self.owned_by(url:, email:)
    email = email.to_s.strip.downcase
    normalized = UrlNormalizer.call(url) rescue nil
    return if normalized.nil? || email.empty?

    active.where(url: normalized).where("LOWER(contact_email) = ?", email).order(:id).first
  end

  # Starts a payment that brings this listing's total up to new_total, so the owner pays only the
  # difference. Returns [payment, nil], or [nil, error message].
  def start_raise(new_total)
    return [ nil, "This listing has been hidden by a moderator." ] if hidden?
    return [ nil, "A payment for this listing is already in progress. Finish it, or wait until we've checked it." ] if open_payment

    rule = BidRules.validate(new_total: new_total, current_total: total_amount, other_totals: Listing.active_totals(except: id))
    return [ nil, rule.error ] unless rule.ok?

    [ payments.create!(amount: new_total - total_amount, kind: total_amount.zero? ? "claim" : "topup"), nil ]
  end

  # Cheapest total that puts this listing at `rank`, counting everyone else.
  def total_for_rank(rank)
    BidRules.min_for_rank(rank, Listing.active_totals(except: id))
  end

  def open_payment
    payments.where(status: %w[awaiting_payment submitted]).order(:created_at).last
  end

  # Looks for the site's icon and stores it. Returns true if one was found.
  def fetch_logo!
    found = LogoFetcher.new(url).call or return false
    transaction do
      (logo || build_logo).update!(data: found.data, content_type: found.content_type, source_url: found.source_url)
      update_columns(logo_updated_at: Time.current)
    end
    true
  end

  def host
    URI.parse(url).host
  rescue URI::InvalidURIError
    url
  end

  private

  def normalize_url
    @url_error = nil
    return if url.blank?

    self.url = UrlNormalizer.call(url)
  rescue UrlNormalizer::Error => e
    @url_error = e.message
  end

  def url_was_valid
    errors.add(:url, @url_error) if @url_error
  end

  def url_not_already_listed
    return if url.blank? || @url_error

    if Listing.active.where(url: url).exists?
      errors.add(:url, "is already on the leaderboard. If it's yours, enter the email you listed it with and " \
                       "you'll pay only the difference, or use your private manage link.")
    end
  end

  def assign_slug
    return if slug.present? || name.blank?

    base = name.parameterize.presence || "listing"
    candidate = base
    n = 2
    while Listing.exists?(slug: candidate)
      candidate = "#{base}-#{n}"
      n += 1
    end
    self.slug = candidate
  end
end
