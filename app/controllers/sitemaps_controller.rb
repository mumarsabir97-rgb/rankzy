# /sitemap.xml: the public pages and every live listing, so search engines find them all.
class SitemapsController < ApplicationController
  def show
    @listings = Listing.active.select(:slug, :updated_at)
    expires_in 1.hour, public: true
  end
end
