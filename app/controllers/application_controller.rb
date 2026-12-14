class ApplicationController < ActionController::Base
  # Colour themes defined in application.css. Default first.
  THEMES = { "light" => "Light", "dark" => "Dark" }.freeze

  helper_method :current_theme, :price_to_take_top, :owns_listing?, :policy_page?

  OWNED_LISTINGS_LIMIT = 10

  after_action :record_visit

  rescue_from ActiveRecord::RecordNotFound do
    render file: Rails.public_path.join("404.html"), status: :not_found, layout: false
  end

  private

  # Counts successful public page views for the traffic map. Never breaks the page.
  def record_visit
    return unless request.get? && request.format.html? && response.status == 200 && Visit.trackable?(request)

    Visit.record(request, GeoLookup.from(request))
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("Visit not recorded: #{e.message}")
  end

  # There are no accounts. Instead this browser remembers the listings it created or opened through a
  # manage link, in a signed cookie, so it can offer "raise yours instead" and show the manage link.
  def remember_listing(listing)
    tokens = ([ listing.manage_token ] + owned_tokens).uniq.first(OWNED_LISTINGS_LIMIT)
    cookies.signed.permanent[:owned_listings] = { value: tokens, httponly: true }
  end

  def owned_tokens
    Array(cookies.signed[:owned_listings]).grep(String)
  end

  def owned_listings
    tokens = owned_tokens
    tokens.empty? ? Listing.none : Listing.where(manage_token: tokens)
  end

  def owns_listing?(listing)
    owned_tokens.include?(listing.manage_token)
  end

  # Pricing, terms, privacy and refunds state the rules only, so the header leaves out the live #1 price there.
  def policy_page?
    controller_name == "pages" && %w[pricing terms privacy refunds].include?(action_name)
  end

  # Shown in the header on every other page: the lowest bid that takes #1 right now.
  def price_to_take_top
    @price_to_take_top ||= BidRules.min_for_rank(1, Listing.active_totals)
  end

  # Visitors flip the theme with the sun/moon button (?theme=dark); the choice is remembered for a year.
  def current_theme
    @current_theme ||= begin
      cookies[:theme] = { value: params[:theme], expires: 1.year } if THEMES.key?(params[:theme])
      THEMES.key?(cookies[:theme]) ? cookies[:theme] : THEMES.keys.first
    end
  end
end
