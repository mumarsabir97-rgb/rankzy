# Where a visitor is, from the location headers Cloudflare adds in front of the app.
# Turn them on in Cloudflare: Rules > Transform Rules > Managed Transforms >
# "Add visitor location headers". Without Cloudflare, visits are still counted, just with no location.
module GeoLookup
  UNKNOWN_COUNTRIES = %w[XX T1].freeze # unknown, Tor

  def self.from(request)
    h = request.headers
    country = h["CF-IPCountry"].to_s.upcase
    return {} unless country.match?(/\A[A-Z]{2}\z/) && !UNKNOWN_COUNTRIES.include?(country)

    lat = Float(h["CF-IPLatitude"], exception: false)
    lng = Float(h["CF-IPLongitude"], exception: false)
    lat = lng = nil unless lat&.between?(-90, 90) && lng&.between?(-180, 180)

    { country: country,
      region_code: clean(h["CF-Region-Code"], 8),
      region: clean(h["CF-Region"]),
      city: clean(h["CF-IPCity"]),
      latitude: lat, longitude: lng }
  end

  def self.clean(value, max = 80)
    value.to_s.strip.presence&.first(max)
  end
end
