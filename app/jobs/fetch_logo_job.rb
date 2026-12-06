class FetchLogoJob < ApplicationJob
  def perform(listing_id)
    listing = Listing.find_by(id: listing_id) or return
    listing.fetch_logo!
  end
end
