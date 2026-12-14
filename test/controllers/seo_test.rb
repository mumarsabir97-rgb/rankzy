require "test_helper"

class SeoTest < ActionDispatch::IntegrationTest
  test "sitemap lists the home page and live listings only" do
    get "/sitemap.xml"
    assert_response :success
    assert_equal "application/xml", response.media_type
    assert_includes response.body, "<loc>http://www.example.com/</loc>"
    Listing.active.each { |l| assert_includes response.body, "/listings/#{l.slug}" }
    Listing.where.not(status: :active).each { |l| assert_not_includes response.body, "/listings/#{l.slug}<" }
  end

  test "home page has a canonical link, favicon and site structured data" do
    get "/?theme=dark"
    assert_response :success
    assert_includes response.body, %(<link rel="canonical" href="http://www.example.com/">)
    assert_includes response.body, %(href="/favicon.ico")
    assert_includes response.body, %("@type":"WebSite")
  end
end
