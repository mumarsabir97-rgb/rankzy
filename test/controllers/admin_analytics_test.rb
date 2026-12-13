require "test_helper"

class AdminAnalyticsTest < ActionDispatch::IntegrationTest
  setup do
    ENV["ADMIN_PASSWORD"] = "secret"
    @admin = { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials("admin", "secret") }
  end

  test "needs the admin password" do
    get admin_analytics_path
    assert_response :unauthorized
  end

  test "renders every range, empty or not" do
    AdminStats::RANGES.each_key do |range|
      get admin_analytics_path(range: range), headers: @admin
      assert_response :success
    end

    now = Time.current
    Visit.insert_all(Array.new(3) { |i| { day: Time.zone.today, visitor_hash: "v#{i}", views: 2, country: "PK", city: "Lahore", created_at: now, updated_at: now } })
    listing = create_listing(name: "Dost", total: 5_000)
    listing.payments.create!(amount: 1_000, kind: "topup").submit_proof(pay_method: "raast", reference: "TID12345", payer_name: "Ali")

    AdminStats::RANGES.each_key do |range|
      get admin_analytics_path(range: range), headers: @admin
      assert_response :success
    end
    assert_select ".vchart", 3
    assert_select ".kpi-alert strong", "1"
    assert_select ".bars li", text: /Lahore/
    assert_select ".bars li", text: /Dost/
  end

  test "counts revenue in the range and compares with the period before" do
    listing = create_listing(name: "Dost", total: 2_000)
    old = credit(listing, 1_000)
    old.update_columns(approved_at: 10.days.ago)
    Visit.insert_all([ { day: Time.zone.today, visitor_hash: "a", views: 4, created_at: Time.current, updated_at: Time.current } ])

    week = AdminStats.new("7d")
    assert_equal 2_000, week.revenue
    assert_equal 1_000, week.revenue(week.previous_period)
    assert_equal 2_000, week.average_payment
    assert_equal [ 1, 4 ], [ week.visitors, week.views ]
    assert_equal AdminStats::MIN_CHART_DAYS, week.daily_revenue.size
    assert_equal 2_000, week.daily_revenue.last.last
    assert_equal [ "Visitors", 1 ], week.funnel.first
    assert_equal 100, AdminStats.change(2_000, 1_000)
    assert_nil AdminStats.change(5, 0)
  end
end
