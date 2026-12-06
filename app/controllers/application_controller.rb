class ApplicationController < ActionController::Base
  # Colour themes defined in application.css. Default first.
  THEMES = {
    "emerald" => "Emerald & Mint",
    "navy" => "Navy & Amber",
    "gold" => "Charcoal & Gold"
  }.freeze

  helper_method :current_theme, :theme_preview?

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

  # In development, ?theme=navy switches themes and remembers the choice, so they can be compared.
  def theme_preview?
    Rails.env.development?
  end

  def current_theme
    @current_theme ||= begin
      if theme_preview? && THEMES.key?(params[:theme])
        cookies[:theme] = params[:theme]
      end
      theme_preview? && THEMES.key?(cookies[:theme]) ? cookies[:theme] : THEMES.keys.first
    end
  end
end
