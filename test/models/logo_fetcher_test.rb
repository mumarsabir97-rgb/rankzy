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
