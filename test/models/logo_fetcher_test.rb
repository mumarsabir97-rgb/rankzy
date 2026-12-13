require "test_helper"

class LogoFetcherTest < ActiveSupport::TestCase
  PNG64 = "\x89PNG\r\n\x1a\n".b + "\x00\x00\x00\x0dIHDR".b + [ 64, 64 ].pack("NN") + ("\x00".b * 40)
  PNG16 = "\x89PNG\r\n\x1a\n".b + "\x00\x00\x00\x0dIHDR".b + [ 16, 16 ].pack("NN") + ("\x00".b * 40)

  def fetcher(pages)
    http = ->(u, _limit) { (body = pages[u]) && [ body.dup, "text/html", u ] }
    LogoFetcher.new("https://shop.example", http: http, resolver: ->(_) { [ "93.184.216.34" ] })
  end

  test "prefers the biggest declared icon and skips svg" do
    html = <<~HTML
      <link rel="icon" href="/fav-16.png" sizes="16x16">
      <link rel="icon" type="image/svg+xml" href="/logo.svg">
      <link rel='apple-touch-icon' href='/touch.png'>
    HTML
    result = fetcher("https://shop.example" => html, "https://shop.example/touch.png" => PNG64).call
    assert_equal [ "image/png", "https://shop.example/touch.png" ], [ result.content_type, result.source_url ]
  end

  test "falls back to /favicon.ico, and rejects icons too small to look good" do
    ico = "\x00\x00\x01\x00\x01\x00".b + [ 48, 48 ].pack("CC") + ("\x00".b * 30)
    assert_equal "image/x-icon", fetcher("https://shop.example" => "<html></html>", "https://shop.example/favicon.ico" => ico).call.content_type
    assert_nil fetcher("https://shop.example" => "<link rel=icon href=/i.png>", "https://shop.example/i.png" => PNG16).call
  end

  test "finds the logo image by its file name, and takes a mid-size copy from its srcset" do
    html = %(<img src="/up/Acme-Logo-White.png" class="sp-image" srcset="/up/Acme-Logo-White-150x150.png 150w, /up/Acme-Logo-White-300x89.png 300w, /up/Acme-Logo-White.png 2048w">)
    assert_equal [ "https://shop.example/favicon.ico", "https://shop.example/up/Acme-Logo-White-300x89.png" ],
                 fetcher("https://shop.example" => html).candidates
  end

  test "uses the og:image when the page has nothing else" do
    html = %(<meta property="og:image" content="https://shop.example/share.png">)
    assert_equal "https://shop.example/share.png", fetcher("https://shop.example" => html, "https://shop.example/share.png" => PNG64).call.source_url
  end

  test "prefers a large logo to a small favicon, but keeps the small one if nothing better turns up" do
    png40 = "\x89PNG\r\n\x1a\n".b + "\x00\x00\x00\x0dIHDR".b + [ 40, 40 ].pack("NN") + ("\x00".b * 40)
    html = %(<link rel="icon" href="/fav.png"><img class="site-logo" src="/logo.png">)
    pages = { "https://shop.example" => html, "https://shop.example/fav.png" => png40 }
    assert_equal "https://shop.example/fav.png", fetcher(pages).call.source_url
    assert_equal "https://shop.example/logo.png", fetcher(pages.merge("https://shop.example/logo.png" => PNG64)).call.source_url
  end

  test "a candidate that fails moves on to the next one" do
    http = lambda do |u, _limit|
      raise LogoFetcher::Blocked, "too big" if u.end_with?("/big.png")
      { "https://shop.example" => %(<link rel="icon" href="/big.png">), "https://shop.example/favicon.ico" => PNG64 }[u]&.then { |b| [ b.dup, "text/html", u ] }
    end
    result = LogoFetcher.new("https://shop.example", http: http, resolver: ->(_) { [ "93.184.216.34" ] }).call
    assert_equal "https://shop.example/favicon.ico", result.source_url
  end

  test "asks Shopify's CDN for a large copy, not the 32px favicon the theme requests" do
    html = %(<link rel="icon" type="image/png" href="//cdn.example/cdn/shop/files/fav.png?crop=center&height=32&v=1&width=32">)
    assert_equal "https://cdn.example/cdn/shop/files/fav.png?v=1&width=256", fetcher("https://shop.example" => html).candidates.first
  end

  test "falls back to the header logo image when there is no favicon" do
    html = %(<img src="/a.jpg" class="hero"><img src="//shop.example/logo.jpg?v=1&amp;width=600" class="header__heading-logo">)
    jpeg = "\xFF\xD8\xFF\xE0".b + ("\x00".b * 20)
    result = fetcher("https://shop.example" => html, "https://shop.example/logo.jpg?v=1&width=600" => jpeg).call
    assert_equal [ "image/jpeg", "https://shop.example/logo.jpg?v=1&width=600" ], [ result.content_type, result.source_url ]
  end

  test "keeps only real image bytes, whatever the server claims" do
    assert_nil fetcher("https://shop.example" => "<link rel=icon href=/x.png>", "https://shop.example/x.png" => "<script>alert(1)</script>").call
  end

  test "refuses hosts that resolve to private or local addresses" do
    %w[127.0.0.1 10.1.2.3 169.254.169.254 192.168.1.1 ::1 fd00::1 ::ffff:127.0.0.1].each do |ip|
      f = LogoFetcher.new("http://evil.example", resolver: ->(_) { [ ip ] })
      assert_raises(LogoFetcher::Blocked, ip) { f.resolve!("evil.example") }
      assert_nil f.call
    end
    mixed = LogoFetcher.new("http://x.example", resolver: ->(_) { [ "93.184.216.34", "10.0.0.1" ] })
    assert_raises(LogoFetcher::Blocked) { mixed.resolve!("x.example") }
    assert_equal "93.184.216.34", LogoFetcher.new("http://x.example", resolver: ->(_) { [ "93.184.216.34" ] }).resolve!("x.example")
  end
end
