class LogosController < ApplicationController
  # Stored icon bytes, cached for a year: the URL carries ?v=<logo_updated_at>, so a new logo gets a new URL.
  def show
    listing = Listing.find_by!(slug: params[:slug])
    logo = listing.logo or raise ActiveRecord::RecordNotFound

    expires_in 1.year, public: true
    response.headers["Content-Security-Policy"] = "default-src 'none'; sandbox"
    send_data logo.data, type: logo.content_type, disposition: "inline"
  end
end
