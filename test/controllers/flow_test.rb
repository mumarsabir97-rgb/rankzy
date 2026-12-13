require "test_helper"

class FlowTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper
  setup do
    ENV["ADMIN_PASSWORD"] = "secret"
    @admin = { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials("admin", "secret") }
  end

  test "leaderboard renders, both boards" do
    create_listing(name: "Alpha", total: 3_000)
    get root_path
    assert_response :success
    assert_match "Alpha", response.body
    get root_path(board: "today")
    assert_response :success
    assert_match "Alpha", response.body
  end

  test "today's figures count only today's payments, not all-time totals" do
    old_timer = create_listing(name: "Old Timer", total: 50_000)
    old_timer.payments.update_all(approved_at: 3.days.ago)
    credit(old_timer, 500)
    other = create_listing(name: "Other", total: 2_000)
    other.payments.update_all(approved_at: 2.days.ago)

    get root_path
    assert_select ".mini li", 1
    assert_select ".mini li", text: /Old Timer\s*Rs 500\z/
    assert_select ".summary div", text: /Bid today\s*Rs 500\z/
    assert_select ".summary div", text: /Bid all-time\s*Rs 52,500\z/
  end

  test "every all-time row shows its claim price; filtered and today boards don't" do
    create_listing(name: "Alpha", total: 3_000)
    create_listing(name: "Beta", total: 2_000)
    get root_path
    assert_select ".lboard .claim-link", 2
    assert_select ".claim-link[href=?]", new_listing_path(rank: 1), text: /Claim #1 for Rs 3,500/
    get root_path(board: "today")
    assert_select ".claim-link", 0
    get root_path(category: "SaaS")
    assert_select ".claim-link", 0
  end

  test "light is the default theme; the header toggle switches to dark and it is remembered" do
    get root_path
    assert_select "html[data-theme=light]"
    assert_select "a.theme-toggle[href=?]", root_path(theme: "dark")
    get root_path(theme: "dark")
    assert_select "html[data-theme=dark]"
    assert_select "a.theme-toggle[href=?]", root_path(theme: "light")
    get faq_path
    assert_select "html[data-theme=dark]"
    get root_path(theme: "nonsense")
    assert_select "html[data-theme=dark]"
  end

  test "search finds listings by name, tagline, category or website and shows their real rank" do
    create_listing(name: "Alpha Pay", total: 9_000, tagline: "Wallet for students", category: "Fintech", url: "alphapay.pk")
    create_listing(name: "Chai Spot", total: 5_000, tagline: "Tea delivery in Lahore", category: "Food & Delivery", url: "chaispot.pk")
    create_listing(name: "Kitab", total: 3_000, tagline: "Second-hand books", category: "Education", url: "kitab-ghar.pk")

    get root_path(q: "chai")
    assert_select ".lrow", 1
    assert_select ".lrow .lrow-rank", /#2/          # its place on the board, not #1 of the results
    assert_select ".lrow.tier-2"
    assert_select ".claim-link", 0                   # claim prices only on the full board
    assert_select ".search-summary", /1 listing matching “chai”/

    get root_path(q: "LAHORE")                       # tagline, any case
    assert_select ".lrow-name", "Chai Spot"
    get root_path(q: "kitab-ghar")                   # website
    assert_select ".lrow-name", "Kitab"
    get root_path(q: "fintech")                      # category
    assert_select ".lrow-name", "Alpha Pay"
    get root_path(q: "tea lahore")                   # every word must match
    assert_select ".lrow", 1
    get root_path(q: "tea karachi")
    assert_select ".lrow", 0
    assert_select ".empty-title", /Nothing matches “tea karachi”/
    get root_path(q: "100%")                         # % is a character, not a wildcard
    assert_select ".lrow", 0

    get root_path(q: "chai", category: "Education")  # search inside a category
    assert_select ".lrow", 0
    assert_select ".cat-pills a[href=?]", root_path(category: "Fintech", q: "chai")
  end

  test "search on the Today board ranks by today's bids" do
    a = create_listing(name: "Alpha", total: 9_000)
    b = create_listing(name: "Beta Books", total: 2_000)
    Payment.update_all(approved_at: 2.days.ago)
    credit(a, 1_000)
    credit(b, 3_000)

    get root_path(board: "today", q: "beta")
    assert_select ".lrow", 1
    assert_select ".lrow .lrow-rank", /#1/
    assert_select ".lrow-amt", "Rs 3,000"
  end

  test "pages carry the logo, favicons and a share image" do
    get root_path
    assert_select ".site-header .logo svg.mark"
    assert_select "link[rel=icon][href='/icon.svg']"
    assert_select "link[rel=apple-touch-icon][href='/apple-touch-icon.png']"
    assert_select "meta[property='og:image'][content=?]", "http://www.example.com/og-image.png"
    %w[icon.svg icon.png apple-touch-icon.png og-image.png].each { |f| assert File.exist?(Rails.public_path.join(f)), f }
  end

  test "the hero lets you pick a spot at its real price and hands it to the claim form" do
    Listing.create!(name: "Top", tagline: "x", url: "top.pk", category: "AI", contact_email: "a@top.pk",
                    status: "active", total_amount: 3_000, activated_at: 1.day.ago)
    get root_path
    assert_select "form.spot-card[action=?][method=get]", new_listing_path
    # One listing on the board: only #1 and the next free spot (#2) can be picked.
    assert_select ".spot-option input[name=rank]", 2
    assert_select ".spot-option input[name=rank][value='1'][checked][data-price='3500']"
    assert_select ".spot-option input[name=rank][value='2'][data-price='1000']"
    assert_select "[data-hero-label]", "Claim #1 for Rs 3,500"
    assert_select ".spot-card input[name=url][required]"
    assert_select ".cat-pills a", Listing::CATEGORIES.size + 1

    get new_listing_path(url: "kapra.pk", rank: "1")
    assert_response :success
    assert_select "input[name=amount][value='3500']"
    assert_select "input[name='listing[url]'][value='kapra.pk']"
  end

  test "listing page: standing, claim price for visitors, nearby listings and running totals" do
    create_listing(name: "Alpha", total: 10_000)
    beta = create_listing(name: "Beta", total: 4_000)
    credit(beta, 1_000)
    create_listing(name: "Gamma", total: 2_000)

    get listing_path(beta)
    assert_select ".detail-rank", /Rank #2/
    assert_select ".standing li", text: /To #1\s*Rs 5,000 behind/
    assert_select ".standing li", text: /Over #3\s*Rs 3,000 ahead/
    assert_select ".boost a.btn-primary[href=?]", new_listing_path(rank: 2), text: "Claim #2"
    assert_select ".boost-price", /Rs 5,100/
    assert_select ".nearby li", 3
    assert_select ".nearby li.is-current strong", "Beta"
    assert_select ".timeline li", 2
    assert_select ".timeline li:first-child .timeline-side", /Total Rs 5,000/
    assert_select ".timeline li:last-child .timeline-side", /Total Rs 4,000/
  end

  test "the owner's browser sees boost prices that open the manage page" do
    create_listing(name: "Alpha", total: 10_000)
    create_listing(name: "Beta", total: 5_000)
    gamma = create_listing(name: "Gamma", total: 2_000)

    get manage_path(gamma.manage_token) # remembers the listing in this browser
    get listing_path(gamma)
    assert_select ".boost h2", "Boost to #2"
    assert_select ".boost a.btn-primary[href=?]", manage_path(gamma.manage_token, new_total: 5_100)
    assert_select ".boost", text: /pay only the difference: Rs 3,100/
    assert_select ".boost a.btn[href=?]", manage_path(gamma.manage_token, new_total: 10_500), text: /Take #1 for Rs 10,500/

    get manage_path(gamma.manage_token, new_total: 5_100)
    assert_select "input[name=new_total][value='5100']"
  end

  test "full claim flow: list, pay, approve, then raise" do
    post listings_path, params: {
      listing: { name: "Kapra AI", tagline: "AI try-on", url: "kapra.pk", category: "AI", contact_email: "u@kapra.pk" },
      amount: "2,000"
    }
    payment = Payment.last
    assert_redirected_to payment_path(payment)
    assert_equal 2_000, payment.amount

    assert_enqueued_email_with PaymentMailer.with(payment: payment), :received do
      patch payment_path(payment), params: { payment: { pay_method: "raast", reference: "RST998877", payer_name: "Umar" } }
    end
    assert_redirected_to payment_path(payment)
    assert payment.reload.submitted?

    assert_enqueued_email_with PaymentMailer.with(payment: payment), :approved do
      patch approve_admin_payment_path(payment.id), headers: @admin
    end
    assert payment.reload.approved?
    listing = payment.listing.reload
    assert listing.active?

    get listing_path(listing)
    assert_response :success

    post manage_raise_path(listing.manage_token), params: { new_total: "3500" }
    topup = listing.payments.order(:created_at).last
    assert_redirected_to payment_path(topup)
    assert_equal 1_500, topup.amount
    assert topup.topup?
  end

  test "listing again with the same website and email offers to pay only the difference" do
    create_listing(name: "Leader", total: 48_500)
    mine = create_listing(name: "Mine", url: "mine.pk", total: 1_000, contact_email: "owner@mine.pk")

    post listings_path, params: {
      listing: { name: "Mine again", tagline: "t", url: "https://www.mine.pk/", category: "AI", contact_email: " OWNER@mine.pk" },
      amount: "49,000"
    }
    assert_response :success
    assert_select "h1", "Pay only the difference"
    assert_select ".stats div", text: /Rs 48,000\s*you pay now/

    post raise_existing_listing_path, params: { url: "mine.pk", contact_email: "owner@mine.pk", new_total: "49000" }
    topup = mine.payments.order(:id).last
    assert_redirected_to payment_path(topup)
    assert_equal 48_000, topup.amount
    assert topup.topup?
    assert_equal 2, Listing.count

    # Matching by email must not hand out the private manage link.
    follow_redirect!
    assert_no_match mine.manage_token, response.body
  end

  test "the claim form looks up website + email and the raise goes straight to payment" do
    create_listing(name: "Leader", total: 48_500)
    mine = create_listing(name: "Mine", url: "mine.pk", total: 1_000, contact_email: "owner@mine.pk")

    get lookup_listing_path, params: { url: "https://www.mine.pk/", email: " OWNER@mine.pk", rank: 1 }, as: :json
    data = response.parsed_body
    assert data["match"]
    assert_equal "Mine", data["name"]
    assert_equal 1_000, data["total"]
    assert_equal 1_100, data["min_total"]
    assert_equal 49_000, data["rank_total"]
    assert_equal [ 48_500 ], data["others"]
    assert_not_includes response.body, mine.manage_token

    get lookup_listing_path, params: { url: "mine.pk", email: "someone@else.pk" }, as: :json
    assert_equal({ "match" => false }, response.parsed_body)

    # Name, tagline and category are hidden on the form once matched, so they aren't sent.
    post listings_path, params: {
      listing: { url: "mine.pk", contact_email: "owner@mine.pk" }, amount: "49,000", raise_existing: "1"
    }
    topup = mine.payments.order(:id).last
    assert_redirected_to payment_path(topup)
    assert_equal 48_000, topup.amount
    assert topup.topup?
  end

  test "pay-the-difference needs the website and the email to match" do
    create_listing(name: "Mine", url: "mine.pk", total: 1_000, contact_email: "owner@mine.pk")

    post listings_path, params: {
      listing: { name: "Copycat", tagline: "t", url: "mine.pk", category: "AI", contact_email: "someone@else.pk" }, amount: "2000"
    }
    assert_response :unprocessable_entity
    assert_match "already on the leaderboard", response.body

    post raise_existing_listing_path, params: { url: "mine.pk", contact_email: "someone@else.pk", new_total: "5000" }
    assert_redirected_to new_listing_path
    assert_equal 1, Payment.count
  end

  test "this browser remembers its listing: claim #1 offers a raise for the difference" do
    create_listing(name: "Leader", total: 10_000)
    post listings_path, params: {
      listing: { name: "Mine", tagline: "t", url: "mine.pk", category: "AI", contact_email: "owner@mine.pk" }, amount: "2000"
    }
    payment = Payment.last
    follow_redirect!
    assert_match payment.listing.manage_token, response.body # the creator sees their manage link
    payment.approve!
    mine = payment.listing.reload

    get new_listing_path(rank: 1)
    assert_select ".existing-notice a[href=?]", manage_path(mine.manage_token, new_total: 10_500), text: /pay only Rs 8,500/

    get manage_path(mine.manage_token, new_total: 10_500)
    assert_select "input[name=new_total][value='10500']"
  end

  test "claim below minimum is rejected" do
    post listings_path, params: {
      listing: { name: "Cheap", tagline: "t", url: "cheap.pk", category: "AI", contact_email: "u@cheap.pk" },
      amount: "500"
    }
    assert_response :unprocessable_entity
    assert_equal 0, Listing.count
  end

  test "taking #1 needs the margin" do
    create_listing(name: "Leader", total: 10_000)
    post listings_path, params: {
      listing: { name: "Challenger", tagline: "t", url: "challenger.pk", category: "AI", contact_email: "u@c.pk" },
      amount: "10200"
    }
    assert_response :unprocessable_entity
    assert_match "10,500", response.body
  end

  test "outbound click is counted and tagged" do
    listing = create_listing(name: "Clicky", url: "clicky.pk", total: 1_000)
    get go_path(listing.slug)
    assert_redirected_to "https://clicky.pk?utm_source=rankzy"
    assert_equal 1, listing.reload.clicks_count
  end

  test "admin requires password" do
    get admin_root_path
    assert_response :unauthorized
    get admin_root_path, headers: @admin
    assert_response :success
  end
end
