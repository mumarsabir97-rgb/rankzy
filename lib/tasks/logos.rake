namespace :logos do
  desc "Fetch logos for listings that don't have one (FORCE=1 refetches all)"
  task fetch: :environment do
    scope = ENV["FORCE"] ? Listing.all : Listing.where(logo_updated_at: nil)
    scope.find_each do |listing|
      found = listing.fetch_logo!
      puts "#{found ? 'ok  ' : 'none'} #{listing.name} (#{listing.host})"
    end
  end
end
