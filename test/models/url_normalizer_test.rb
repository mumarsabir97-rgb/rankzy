require "minitest/autorun"
require_relative "../../app/models/url_normalizer"

# Pure Ruby, no Rails needed: ruby test/models/url_normalizer_test.rb
class UrlNormalizerTest < Minitest::Test
  def n(s) = UrlNormalizer.call(s)

  def test_adds_https_and_strips_www_query_fragment
    assert_equal "https://example.pk", n("example.pk")
    assert_equal "https://example.pk", n("http://www.Example.pk/?ref=abc#top")
    assert_equal "https://example.pk/app", n("https://example.pk/app/?utm_source=x")
  end

  def test_x_handle
    assert_equal "https://x.com/umar_dev", n("@umar_dev")
  end

  def test_blocks_chat_links_and_shorteners
    %w[wa.me/923001234567 https://chat.whatsapp.com/abc t.me/channel discord.gg/x bit.ly/abc https://www.linktr.ee/me].each do |bad|
      assert_raises(UrlNormalizer::Error, bad) { n(bad) }
    end
  end

  def test_rejects_garbage
    [ "", "   ", "not a url", "localhost", "javascript:alert(1)", "ftp://example.pk" ].each do |bad|
      assert_raises(UrlNormalizer::Error, bad.inspect) { n(bad) }
    end
  end
end
