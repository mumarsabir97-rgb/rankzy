require "test_helper"

class LogosTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "a new listing queues a logo fetch" do
    assert_enqueued_with(job: FetchLogoJob) { create_listing(name: "Queued") }
  end

  test "stored logo is served, cached, and shown on the board with an initials fallback" do
    listing = create_listing(name: "Logo Co", total: 2_000)
    listing.create_logo!(data: LogoFetcherTest::PNG64, content_type: "image/png")
    listing.update_columns(logo_updated_at: Time.current)

    get root_path
    assert_select ".lrow .avatar.has-logo img[src=?]", logo_path(listing.slug, v: listing.logo_updated_at.to_i)
    assert_select ".lrow .avatar.has-logo", text: "LC"

    get logo_path(listing.slug, v: 1)
    assert_response :success
    assert_equal "image/png", response.media_type
    assert_match(/max-age=3155\d{4}, public/, response.headers["Cache-Control"])
    assert_match "sandbox", response.headers["Content-Security-Policy"]
  end

  test "no logo: initials only, and the logo url is a 404" do
    listing = create_listing(name: "Plain", total: 1_000)
    get root_path
    assert_select ".lrow .avatar:not(.has-logo)", text: "P"
    get logo_path(listing.slug)
    assert_response :not_found
  end
end
