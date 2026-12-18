require "test_helper"

# Paddle's website review looks for these pages, linked from every page, and for no template text.
class PolicyPagesTest < ActionDispatch::IntegrationTest
  include PaddleTestHelper

  test "pricing, terms, privacy and refunds are linked in the footer of every page" do
    get root_path
    %w[/pricing /terms /privacy /refunds /service-policy /contact].each do |path|
      assert_select ".footer-links a[href=?]", path
      get path
      assert_response :success
      assert_no_match(/template|lawyer/i, response.body)
    end
  end

  test "the seller name and support email come from the environment" do
    ENV["LEGAL_NAME"] = "Example Technologies (Pvt) Ltd"
    ENV["SUPPORT_EMAIL"] = "help@rankzy.test"
    get terms_path
    assert_match "Example Technologies (Pvt) Ltd", response.body
    assert_match "Premier PayFast", response.body
    assert_select "a[href='mailto:help@rankzy.test']"
    get refunds_path
    assert_select "a[href='mailto:help@rankzy.test']"
  ensure
    ENV.delete("LEGAL_NAME")
    ENV.delete("SUPPORT_EMAIL")
  end

  test "the phone shows on every page, and the address once it is set" do
    get contact_path
    assert_select "a[href='tel:+923320569761']", minimum: 2
    assert_no_match "Shop 12", response.body
    ENV["ADDRESS"] = "Shop 12, Main Boulevard, Lahore"
    get contact_path
    assert_match "Shop 12, Main Boulevard, Lahore", response.body
    get terms_path
    assert_match "Shop 12, Main Boulevard, Lahore", response.body
  ensure
    ENV.delete("ADDRESS")
  end

  test "pricing lists eight packages, each with a price and a way to buy" do
    get pricing_path
    assert_select ".package", 8
    assert_select ".package h3", "Featured"
    assert_select ".package a[href=?]", new_listing_path(amount: 25_000)
    get new_listing_path(amount: 25_000)
    assert_select "input[name=amount][value=?]", "25000"
  end

  test "policy pages name PayFast, mention Paddle only when it's on, and avoid bidding words" do
    %w[/terms /privacy /refunds /pricing /rules /faq /service-policy].each do |path|
      get path
      assert_no_match(/Paddle|\bbids?\b|outbid/i, response.body[%r{<main.*</main>}m], path)
    end
    %w[/terms /privacy /refunds /pricing].each { |path| get path; assert_match "PayFast", response.body, path }
    enable_paddle
    get terms_path
    assert_match "Paddle.com", response.body
  ensure
    restore_paddle
  end

  test "pricing shows rupee prices, and dollar prices once a card rate is set" do
    create_listing(name: "Top", total: 3_000)
    get pricing_path
    assert_select ".doc-figures strong", "Rs 1,000"
    assert_select ".doc-figures strong", "+Rs 500"
    assert_no_match "Rs 3,500", response.body          # the rule only: no #1 price on the page or in the header
    assert_select ".top-chip", 0
    get faq_path
    assert_select ".top-chip", text: /Rs 3,500/        # other pages keep the header chip
    assert_no_match "by card)", response.body
    enable_paddle
    get pricing_path
    assert_match "about $3.58 by card", response.body
  ensure
    restore_paddle
  end

  test "the sitemap lists the policy pages" do
    get sitemap_path
    %w[pricing privacy refunds terms service-policy contact].each { |p| assert_match "/#{p}</loc>", response.body }
  end
end
