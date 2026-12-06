require "test_helper"

class TrafficTest < ActionDispatch::IntegrationTest
  BROWSER = { "HTTP_USER_AGENT" => "Mozilla/5.0 (Macintosh) Safari/605" }.freeze
  LAHORE = { "CF-IPCountry" => "PK", "CF-IPCity" => "Lahore", "CF-Region" => "Punjab", "CF-Region-Code" => "PB",
             "CF-IPLatitude" => "31.55", "CF-IPLongitude" => "74.34" }.freeze

  test "a visitor is counted once a day, with views and location" do
    get root_path, headers: BROWSER.merge(LAHORE)
    get faq_path, headers: BROWSER.merge(LAHORE)

    assert_equal 1, Visit.count
    visit = Visit.last
    assert_equal [ 2, "PK", "PB", "Lahore" ], [ visit.views, visit.country, visit.region_code, visit.city ]
    assert_in_delta 31.55, visit.latitude
    refute_includes visit.attributes.values.map(&:to_s), "127.0.0.1"
  end

  test "bots, admin pages and errors are not counted" do
    get root_path, headers: { "HTTP_USER_AGENT" => "Googlebot/2.1" }
    ENV["ADMIN_PASSWORD"] = "secret"
    get admin_root_path, headers: BROWSER.merge("HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials("admin", "secret"))
    get listing_path("no-such-listing"), headers: BROWSER
    assert_equal 0, Visit.count
  end

  test "bad location headers are ignored, the visit still counts" do
    get root_path, headers: BROWSER.merge("CF-IPCountry" => "XX", "CF-IPLatitude" => "999")
    assert_equal [ nil, nil ], Visit.last.values_at(:country, :latitude)
  end

  test "traffic page shows both maps and every range" do
    get root_path, headers: BROWSER.merge(LAHORE)
    %w[pk world].each do |view|
      %w[today 7d 30d].each do |range|
        get traffic_path(view: view, range: range), headers: BROWSER
        assert_response :success
        assert_select "svg.tmap-#{view} circle.tmap-dot", 1
      end
    end
    get traffic_path, headers: BROWSER
    assert_select ".bars li", text: /Punjab/
    assert_select "text.tmap-label", "Lahore"
  end

  test "home page: a quiet day shows the week, and a small online count is hidden" do
    Visit.insert_all(Array.new(30) { |i| { day: 3.days.ago.to_date, visitor_hash: "old#{i}", country: "PK", created_at: 3.days.ago, updated_at: 3.days.ago } })
    get root_path, headers: BROWSER.merge(LAHORE)
    get root_path, headers: BROWSER
    assert_select ".traffic-card h3", "Visitors this week"
    assert_select ".traffic-card .traffic-line strong", "31"
    assert_select ".traffic-card .live-dot", 0
    assert_select ".traffic-card svg.tmap-pk"
  end

  test "home page: a busy day shows today, with people online" do
    now = Time.current
    Visit.insert_all(Array.new(Visit::QUIET_DAY) { |i| { day: Time.zone.today, visitor_hash: "v#{i}", created_at: now, updated_at: now } })
    get root_path, headers: BROWSER
    assert_select ".traffic-card h3", "Visitors today"
    assert_select ".traffic-card .live-dot", 1
  end
end
