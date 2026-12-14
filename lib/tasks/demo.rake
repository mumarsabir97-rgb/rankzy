# Test data you can add and remove safely.
#
#   bin/rails demo:load                 # 30 listings, bids over 60 days, 30 days of visitors
#   bin/rails demo:load COUNT=80        # more listings
#   bin/rails demo:load VISITS=0        # listings only
#   bin/rails demo:clear                # shows the dummy data and what stays; changes nothing
#   bin/rails demo:clear CONFIRM=1      # deletes the dummy data, keeps everything else
#
# Demo listings use emails ending in @demo.rankzy.test and demo visits start with "demo-", which is
# how demo:clear finds them (db/seeds.rb tags its samples the same way, so it removes those too). demo:load on production needs
# DEMO_OK=1 (visitors would see fake data); demo:clear doesn't, since it only removes fake data.
namespace :demo do
  DEMO_EMAIL = "@demo.rankzy.test".freeze

  FIRST = %w[Chai Dukaan Safar Kapra Rishta Bazaar Khata Tez Sasta Desi Zaika Ilm Hisaab Rozgar Sehat Ghar
             Mandi Paisa Dost Kitab Raasta Dhaba Sabzi Darzi Mehfil Taleem Kisan Qalam Sitara Rang].freeze
  LAST = %w[Hub Pal AI Pay Lab Box Go Wala Point Mate Desk Cloud Kit Ly Mart Base Flow Works Link Track].freeze
  TAGLINES = [
    "Inventory and khata for small shops, in Urdu", "Book a verified electrician in 30 minutes",
    "Past papers and AI tutoring for board exams", "Invoices and PKR payouts for freelancers",
    "Compare mobile packages across every network", "Order fresh sabzi from your nearest mandi",
    "Find tailors near you and track your order", "Plan northern area trips with local guides",
    "Verified plot listings with document checks", "Track school fees and send reminders",
    "AI try-on for lawn and festive suits", "Rent tools from people in your area",
    "Job board for remote work from Pakistan", "Split bills with friends and settle in Raast",
    "Doctor appointments with live wait times", "Grocery prices compared across stores",
    "Learn to code in Urdu, one lesson a day", "Wedding vendors with real reviews and prices",
    "Solar quotes from verified installers", "Second-hand phones checked by technicians"
  ].freeze
  CITIES = [ # city, country, region code, region, lat, lng, weight
    [ "Karachi", "PK", "SD", "Sindh", 24.86, 67.01, 30 ], [ "Lahore", "PK", "PB", "Punjab", 31.55, 74.34, 26 ],
    [ "Islamabad", "PK", "IS", "Islamabad", 33.69, 73.05, 12 ], [ "Rawalpindi", "PK", "PB", "Punjab", 33.60, 73.04, 8 ],
    [ "Faisalabad", "PK", "PB", "Punjab", 31.42, 73.09, 7 ], [ "Peshawar", "PK", "KP", "Khyber Pakhtunkhwa", 34.01, 71.58, 6 ],
    [ "Multan", "PK", "PB", "Punjab", 30.20, 71.47, 5 ], [ "Quetta", "PK", "BA", "Balochistan", 30.18, 66.99, 3 ],
    [ "Hyderabad", "PK", "SD", "Sindh", 25.39, 68.37, 3 ], [ "Gilgit", "PK", "GB", "Gilgit-Baltistan", 35.92, 74.31, 1 ],
    [ "Dubai", "AE", "DU", "Dubai", 25.20, 55.27, 5 ], [ "Riyadh", "SA", "01", "Riyadh", 24.71, 46.68, 2 ],
    [ "London", "GB", "ENG", "England", 51.51, -0.13, 3 ], [ "Toronto", "CA", "ON", "Ontario", 43.65, -79.38, 2 ],
    [ "New York", "US", "NY", "New York", 40.71, -74.0, 1 ], [ nil, nil, nil, nil, nil, nil, 2 ]
  ].freeze

  def demo_guard!
    return unless Rails.env.production? && ENV["DEMO_OK"] != "1"

    abort "This is production: visitors would see fake data. Run again with DEMO_OK=1 if you really mean it."
  end

  # A payment made as if at `at`: approved through the normal path, then moved back in time.
  def demo_pay(listing, amount, at)
    payment = listing.payments.create!(amount: amount, kind: listing.total_amount.zero? ? "claim" : "topup")
    payment.submit_proof(pay_method: Payment::PAY_METHODS.keys.sample, reference: "DEMO#{SecureRandom.hex(6).upcase}", payer_name: "Demo Payer")
    payment.approve!
    payment.update_columns(submitted_at: at, approved_at: at, created_at: at, updated_at: at)
    listing.update_columns(activated_at: at) if payment.claim?
    listing.reload
  end

  desc "Add demo listings, bids and visitors (COUNT=30 VISITS=30 days)"
  task load: :environment do
    demo_guard!
    ActiveJob::Base.queue_adapter = :test # don't try to fetch logos for made-up websites

    count = ENV.fetch("COUNT", 30).to_i
    taken = Listing.pluck(:name).to_set
    names = FIRST.product(LAST).map { |a, b| "#{a}#{b}" }.shuffle.reject { |n| taken.include?(n) }.first(count)
    now = Time.current

    names.each_with_index do |name, i|
      listing = Listing.create!(name: name, tagline: TAGLINES.sample, url: "#{name.parameterize}-demo.pk",
                                category: Listing::CATEGORIES.sample, contact_email: "owner#{i}-#{SecureRandom.hex(3)}#{DEMO_EMAIL}")
      # Few big spenders, many small ones: amounts fall off steeply.
      first_at = now - rand(1..60).days - rand(0..86_399).seconds
      demo_pay(listing, [ (BidRules::MIN_CLAIM * (1 + 40 * rand**3)).round(-2), BidRules::MIN_CLAIM ].max, first_at)
      rand(0..3).times do
        at = first_at + rand(0..(now - first_at).to_i).seconds
        demo_pay(listing, (BidRules::MIN_RAISE * rand(1..60)).round(-2), at)
      end
      # Some bids today, so the Today board, ticker and ▲▼ movement have something to show.
      demo_pay(listing, (BidRules::MIN_RAISE * rand(1..80)).round(-2), now - rand(0..(now - now.beginning_of_day).to_i).seconds) if rand < 0.3
      listing.update_columns(clicks_count: rand(5..1500))
    end
    puts "Added #{names.size} demo listings."

    days = ENV.fetch("VISITS", 30).to_i
    if days.positive?
      pool = CITIES.flat_map { |c| [ c ] * c.last }
      rows = (0...days).flat_map do |ago|
        day = Time.zone.today - ago
        Array.new(rand(150..400)) do
          city, country, region_code, region, lat, lng, _ = pool.sample
          at = ago.zero? ? now - rand(0..(now - now.beginning_of_day).to_i) : day.in_time_zone + rand(0..86_399)
          { day: day, visitor_hash: "demo-#{SecureRandom.hex(14)}", views: rand(1..6), country: country, region_code: region_code,
            region: region, city: city, latitude: lat, longitude: lng, created_at: at, updated_at: at }
        end
      end
      rows.each_slice(2_000) { |batch| Visit.insert_all(batch) }
      puts "Added #{rows.size} demo visits over #{days} days."
    end
  end

  # Dummy listings: everything demo:load made, plus the sample listings from db/seeds.rb
  # (emails like demo3@example.com with a "-demo.pk" website). Real listings never match both.
  def demo_listings
    Listing.where("contact_email LIKE ?", "%#{DEMO_EMAIL}")
           .or(Listing.where("contact_email LIKE 'demo%@example.com' AND url LIKE '%-demo.pk%'"))
  end

  desc "Show the dummy data, then remove it with CONFIRM=1 (keeps real listings)"
  task clear: :environment do
    listings = demo_listings
    payments = Payment.where(listing_id: listings.select(:id))
    visits = Visit.where("visitor_hash LIKE 'demo-%'")
    keep = Listing.where.not(id: listings.select(:id))
    money = ->(n) { "Rs #{n.to_i.to_s.reverse.scan(/\d{1,3}/).join(",").reverse}" }

    puts "Dummy data (#{Rails.env}):"
    puts "  #{listings.count} listings, #{payments.count} payments (#{money.(payments.approved.sum(:amount))}), #{visits.count} visits"
    listings.order(total_amount: :desc).pluck(:name).each_slice(6) { |names| puts "    #{names.join(", ")}" }
    puts "Kept: #{keep.count} listings"
    keep.order(:id).pluck(:name, :url, :contact_email, :status).each { |row| puts "    #{row.join("  ")}" }

    unless ENV["CONFIRM"] == "1"
      puts "\nNothing deleted. Run again with CONFIRM=1 to delete the dummy data above."
      next
    end

    ActiveRecord::Base.transaction do
      listings.find_each(&:destroy!) # takes their payments and logos with them
      visits.delete_all
    end
    puts "\nDeleted. #{Listing.count} listings and #{Payment.count} payments remain."
  end
end
