class TrafficController < ApplicationController
  RANGES = { "today" => [ 1, "Today" ], "7d" => [ 7, "7 days" ], "30d" => [ 30, "30 days" ] }.freeze

  def index
    @range = RANGES.key?(params[:range]) ? params[:range] : "7d"
    @view = TrafficMap::VIEWS.key?(params[:view]) ? params[:view] : "pk"
    scope = Visit.last_days(RANGES[@range].first)

    @stats = Visit.summary(scope)
    @map = TrafficMap.new(scope, view: @view)
    @countries = Visit.top_countries(scope)
    @cities = Visit.top_cities(scope)
  end
end
