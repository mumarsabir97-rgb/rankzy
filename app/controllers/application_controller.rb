class ApplicationController < ActionController::Base
  # Colour themes defined in application.css. Default first.
  THEMES = {
    "gold" => "Charcoal & Gold",
    "emerald" => "Emerald & Mint",
    "navy" => "Navy & Amber"
  }.freeze

  helper_method :current_theme, :price_to_take_top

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

  # Shown in the header on every page: the lowest bid that takes #1 right now.
  def price_to_take_top
    @price_to_take_top ||= BidRules.min_for_rank(1, Listing.active_totals)
  end

  # Visitors pick a theme with the switcher (?theme=navy); the choice is remembered for a year.
  def current_theme
    @current_theme ||= begin
      cookies[:theme] = { value: params[:theme], expires: 1.year } if THEMES.key?(params[:theme])
      THEMES.key?(cookies[:theme]) ? cookies[:theme] : THEMES.keys.first
    end
  end
end
