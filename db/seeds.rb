# Demo data for development. Every name here is made up.
return if Rails.env.production?

samples = [
  [ "Dukaan Daari", "Inventory and khata for small shops, in Urdu", "dukaandaari-demo.pk", "Fintech", 48_000 ],
  [ "RishtaReady", "Biodata builder for families, done in 5 minutes", "rishtaready-demo.pk", "Services", 31_500 ],
  [ "ChaiCode", "Bootcamp teaching Rails and React in Urdu", "chaicode-demo.pk", "Education", 22_000 ],
  [ "Biryani Index", "Find and rate biryani spots across Karachi", "biryaniindex-demo.pk", "Food & Delivery", 15_300 ],
  [ "FreelancePK Invoices", "Invoices and PKR payouts for freelancers", "fpk-invoices-demo.pk", "Freelancing", 9_800 ],
  [ "Plot Pal", "Verified plot listings with LDA/CDA checks", "plotpal-demo.pk", "Real Estate", 7_200 ],
  [ "Kapra AI", "AI try-on for lawn and festive suits", "kapra-ai-demo.pk", "AI", 5_000 ],
  [ "Safar Saathi", "Plan northern area trips with local guides", "safarsaathi-demo.pk", "Travel", 2_500 ],
  [ "Matric Mentor", "Past papers and AI tutoring for board exams", "matricmentor-demo.pk", "Education", 1_200 ]
]

samples.each_with_index do |(name, tagline, url, category, total), i|
  listing = Listing.find_or_initialize_by(name: name)
  next if listing.persisted?

  listing.assign_attributes(tagline: tagline, url: url, category: category, contact_email: "demo#{i}@example.com")
  listing.save!

  payment = listing.payments.create!(amount: total, kind: "claim")
  payment.submit_proof(pay_method: "raast", reference: "DEMO#{1000 + i}", payer_name: "Demo Payer")
  payment.approve!
  listing.update_columns(clicks_count: rand(20..900))
end

# Demo traffic for the visitor map: 30 days, mostly Pakistan plus the Gulf/UK/North America diaspora.
if Visit.none?
  cities = [
    # city, country, region code, region, lat, lng, weight
    [ "Karachi", "PK", "SD", "Sindh", 24.86, 67.01, 30 ], [ "Lahore", "PK", "PB", "Punjab", 31.55, 74.34, 26 ],
    [ "Islamabad", "PK", "IS", "Islamabad", 33.69, 73.05, 12 ], [ "Rawalpindi", "PK", "PB", "Punjab", 33.60, 73.04, 8 ],
    [ "Faisalabad", "PK", "PB", "Punjab", 31.42, 73.09, 7 ], [ "Peshawar", "PK", "KP", "Khyber Pakhtunkhwa", 34.01, 71.58, 6 ],
    [ "Multan", "PK", "PB", "Punjab", 30.20, 71.47, 5 ], [ "Hyderabad", "PK", "SD", "Sindh", 25.39, 68.37, 3 ],
    [ "Quetta", "PK", "BA", "Balochistan", 30.18, 66.99, 3 ], [ "Sialkot", "PK", "PB", "Punjab", 32.49, 74.53, 3 ],
    [ "Gujranwala", "PK", "PB", "Punjab", 32.16, 74.19, 3 ], [ "Bahawalpur", "PK", "PB", "Punjab", 29.40, 71.68, 2 ],
    [ "Abbottabad", "PK", "KP", "Khyber Pakhtunkhwa", 34.15, 73.21, 1 ], [ "Gilgit", "PK", "GB", "Gilgit-Baltistan", 35.92, 74.31, 1 ],
    [ "Muzaffarabad", "PK", "JK", "Azad Kashmir", 34.37, 73.47, 1 ],
    [ "Dubai", "AE", "DU", "Dubai", 25.20, 55.27, 5 ], [ "Riyadh", "SA", "01", "Riyadh", 24.71, 46.68, 2 ],
    [ "Jeddah", "SA", "02", "Makkah", 21.49, 39.19, 2 ], [ "Doha", "QA", "DA", "Doha", 25.29, 51.53, 1 ],
    [ "London", "GB", "ENG", "England", 51.51, -0.13, 3 ], [ "Manchester", "GB", "ENG", "England", 53.48, -2.24, 1 ],
    [ "Toronto", "CA", "ON", "Ontario", 43.65, -79.38, 2 ], [ "New York", "US", "NY", "New York", 40.71, -74.0, 1 ],
    [ "Houston", "US", "TX", "Texas", 29.76, -95.37, 1 ], [ "Sydney", "AU", "NSW", "New South Wales", -33.87, 151.21, 1 ],
    [ "Kuala Lumpur", "MY", "14", "Kuala Lumpur", 3.14, 101.69, 1 ],
    [ nil, nil, nil, nil, nil, nil, 2 ] # no location (not behind Cloudflare, VPNs)
  ]
  pool = cities.flat_map { |c| [ c ] * c.last }
  now = Time.current
  rows = (0..29).flat_map do |ago|
    day = Time.zone.today - ago
    Array.new(rand(380..520) + (29 - ago) * 12) do
      city, country, region_code, region, lat, lng, _ = pool.sample
      at = ago.zero? ? now - rand(0..(now - now.beginning_of_day).to_i) : day.in_time_zone + rand(0..86_399)
      { day: day, visitor_hash: "demo-#{SecureRandom.hex(14)}", views: rand(1..6), country: country, region_code: region_code,
        region: region, city: city, latitude: lat, longitude: lng, created_at: at, updated_at: at }
    end
  end
  rows.first(9).each { |r| r[:updated_at] = now - rand(10..240) } # a few "online now"
  rows.each_slice(2_000) { |batch| Visit.insert_all(batch) }
end

puts "Seeded #{Listing.active.count} active listings."
puts "Seeded #{Visit.count} demo visits."
