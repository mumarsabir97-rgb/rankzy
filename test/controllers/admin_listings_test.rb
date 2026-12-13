require "test_helper"

class AdminListingsTest < ActionDispatch::IntegrationTest
  setup do
    ENV["ADMIN_PASSWORD"] = "secret"
    @listing = Listing.create!(name: "Gone", tagline: "x", url: "gone.pk", category: "AI", contact_email: "a@gone.pk",
                               status: "active", total_amount: 3_000, activated_at: 1.day.ago)
    @listing.payments.create!(amount: 3_000, kind: "claim")
  end

  test "admin can delete a listing with its payments" do
    sign_in_admin
    get admin_listings_path
    assert_select "form[action=?] button", admin_listing_path(@listing.id), "Delete"

    assert_difference -> { Listing.count } => -1, -> { Payment.count } => -1 do
      delete admin_listing_path(@listing.id)
    end
    assert_redirected_to admin_listings_path
    follow_redirect!
    assert_match "Gone was deleted", response.body
  end

  test "deleting needs the admin password" do
    assert_no_difference -> { Listing.count } do
      delete admin_listing_path(@listing.id)
    end
    assert_redirected_to admin_login_path
  end
end
