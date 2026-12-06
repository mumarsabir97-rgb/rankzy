require "uri"

# Turns user input into a clean, canonical listing URL.
# - "@handle" becomes https://x.com/handle
# - always https, lowercase host, no "www.", no query string or fragment
#   (so affiliate, referral and tracking links do nothing)
# - chat/invite links and link shorteners are rejected
class UrlNormalizer
  class Error < StandardError; end

  BLOCKED_HOSTS = %w[
    wa.me whatsapp.com chat.whatsapp.com api.whatsapp.com
    t.me telegram.me telegram.org telegram.dog
    discord.gg discord.com discordapp.com
    m.me messenger.com signal.me signal.group
    bit.ly tinyurl.com t.co goo.gl ow.ly is.gd buff.ly cutt.ly rebrand.ly shorturl.at rb.gy tiny.cc linktr.ee
  ].freeze

  def self.call(input)
    new.call(input)
  end

  def call(input)
    s = input.to_s.strip
    raise Error, "can't be blank" if s.empty?

    if (m = s.match(/\A@([A-Za-z0-9_]{1,15})\z/))
      return "https://x.com/#{m[1]}"
    end

    s = "https://#{s}" unless s.match?(%r{\Ahttps?://}i)

    uri = begin
      URI.parse(s)
    rescue URI::InvalidURIError
      raise Error, "is not a valid web address"
    end

    host = uri.host.to_s.downcase.sub(/\Awww\./, "")
    raise Error, "is not a valid web address" unless uri.is_a?(URI::HTTP) && host.include?(".")
    raise Error, "is not a valid web address" unless host.match?(/\A[a-z0-9.-]+\z/)

    if BLOCKED_HOSTS.any? { |b| host == b || host.end_with?(".#{b}") }
      raise Error, "can't be a chat/invite link or a link shortener"
    end

    path = uri.path.to_s.sub(%r{/+\z}, "")
    "https://#{host}#{path}"
  end
end
