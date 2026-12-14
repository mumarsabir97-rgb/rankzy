require "test_helper"

# Paddle's website review looks for these pages, linked from every page, and for no template text.
class PolicyPagesTest < ActionDispatch::IntegrationTest
  include PaddleTestHelper

  test "pricing, terms, privacy and refunds are linked in the footer of every page" do
    get root_path
    %w[/pricing /terms /privacy /refunds].each do |path|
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
    assert_match "Paddle.com is the Merchant of Record", response.body
    assert_select "a[href='mailto:help@rankzy.test']"
    get refunds_path
    assert_select "a[href='mailto:help@rankzy.test']"
  ensure
    ENV.delete("LEGAL_NAME")
    ENV.delete("SUPPORT_EMAIL")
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
    %w[pricing privacy refunds terms].each { |p| assert_match "/#{p}</loc>", response.body }
  end
end
