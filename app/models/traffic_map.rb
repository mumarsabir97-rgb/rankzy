# Builds the visitor map: shaded areas plus a dot per city, sized by visitors.
# Shapes come from config/geo (made by script/build_maps.py; projections must match).
class TrafficMap
  VIEWS = {
    "pk" => { lng0: 59.5, lat0: 38.0, scale: 30.0, kx: Math.cos(30 * Math::PI / 180), width: 520, height: 465, dot: 4..24 },
    "world" => { lng0: -180, lat0: 84, scale: 2.0, kx: 1.0, width: 720, height: 290, dot: 1.6..10 }
  }.freeze

  def self.geo(name)
    @geo ||= {}
    @geo[name] ||= JSON.parse(Rails.root.join("config/geo/#{name}.json").read).freeze
  end

  def self.country_name(code) = geo("countries").dig(code, "name") || code
  def self.province_name(code) = geo("pakistan").dig("provinces", code, "name") || code

  attr_reader :view, :points, :areas

  def initialize(scope, view: "pk")
    @view = VIEWS.key?(view) ? view : "pk"
    @spec = VIEWS.fetch(@view)
    @areas = pakistan? ? scope.where(country: "PK").where.not(region_code: nil).group(:region_code).count : scope.where.not(country: nil).group(:country).count
    @points = build_points(scope)
  end

  def pakistan? = view == "pk"
  def width = @spec[:width]
  def height = @spec[:height]

  # [code, path, name, count] for every shaded area.
  def shapes
    if pakistan?
      self.class.geo("pakistan")["provinces"].map { |code, p| [ code, p["d"], p["name"], @areas.fetch(code, 0) ] }
    else
      self.class.geo("world").map { |code, d| [ code, d, self.class.country_name(code), @areas.fetch(code, 0) ] }
    end
  end

  def neighbours = (self.class.geo("pakistan")["neighbours"] if pakistan?)

  # 0 = no visitors, 1..4 = share of the busiest area (square root, so small areas still show).
  def level(count)
    return 0 if count.zero?
    max = @areas.values.max.to_f
    (Math.sqrt(count / max) * 4).ceil.clamp(1, 4)
  end

  # Up to n city labels, biggest first, skipping any that would overlap one already placed.
  def labels(n)
    placed = []
    points.each do |pt|
      break if placed.size >= n
      next unless pt[:city]
      x, y = pt[:x] + pt[:r] + 4, pt[:y] + 4
      box = [ x - 2, y - 13, x + pt[:city].size * 7.6 + 2, y + 4 ]
      next if placed.any? { |_, b| box[0] < b[2] && b[0] < box[2] && box[1] < b[3] && b[1] < box[3] }
      placed << [ { x: x.round(1), y: y.round(1), text: pt[:city] }, box ]
    end
    placed.map(&:first)
  end

  private

  def build_points(scope)
    rows = scope.where.not(country: nil)
                .group(:country, :city)
                .pluck(:country, :city, Arel.sql("AVG(latitude)"), Arel.sql("AVG(longitude)"), Arel.sql("COUNT(*)"))
    rows = rows.select { |country, *| country == "PK" } if pakistan?
    rows = rows.filter_map do |country, city, lat, lng, count|
      unless lat && lng # no exact spot: fall back to the middle of the country (world view only)
        next if pakistan?
        label = self.class.geo("countries")[country] or next
        lat, lng = label["lat"], label["lng"]
      end
      x, y = project(lat, lng)
      next unless x.between?(0, width) && y.between?(0, height)
      { x: x.round(1), y: y.round(1), count: count,
        label: [ city, self.class.country_name(country) ].compact.join(", "), city: city }
    end
    max = rows.map { |r| r[:count] }.max.to_f
    dot = @spec[:dot]
    rows.each { |r| r[:r] = (dot.begin + (dot.end - dot.begin) * Math.sqrt(r[:count] / max)).round(1) }
        .sort_by { |r| -r[:count] }
  end

  def project(lat, lng)
    [ (lng - @spec[:lng0]) * @spec[:scale] * @spec[:kx], (@spec[:lat0] - lat) * @spec[:scale] ]
  end
end
