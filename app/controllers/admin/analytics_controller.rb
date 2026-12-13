module Admin
  class AnalyticsController < BaseController
    def index
      @range = AdminStats::RANGES.key?(params[:range]) ? params[:range] : "30d"
      @stats = AdminStats.new(@range)
    end
  end
end
