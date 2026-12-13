module Admin
  class ListingsController < BaseController
    def index
      @q = params[:q].to_s.strip
      @listings = Listing.order(created_at: :desc).limit(200)
      @listings = @listings.where("name ILIKE :q OR url ILIKE :q", q: "%#{Listing.sanitize_sql_like(@q)}%") if @q.present?
    end

    def hide
      listing = Listing.find(params[:id])
      listing.update_columns(status: "hidden", updated_at: Time.current)
      redirect_to admin_listings_path, notice: "#{listing.name} is hidden."
    end

    def unhide
      listing = Listing.find(params[:id])
      status = listing.total_amount.positive? ? "active" : "pending"
      listing.update_columns(status: status, activated_at: listing.activated_at || Time.current, updated_at: Time.current)
      redirect_to admin_listings_path, notice: "#{listing.name} is #{status} again."
    end

    # Removes the listing for good, with its payments and logo.
    def destroy
      listing = Listing.find(params[:id])
      listing.destroy!
      redirect_to admin_listings_path(q: params[:q].presence), notice: "#{listing.name} was deleted."
    end
  end
end
