require "net/http"
require "resolv"
require "ipaddr"
require "cgi"

# Finds a listing's icon on its own site: the <link rel="icon"> tags on the home page, then /favicon.ico,
# then the logo <img> in the page, then its og:image share picture.
#
# The URL comes from whoever made the listing, so every request is guarded: http(s) on ports 80/443 only,
# the host must resolve to a public address (we then connect to that exact address, so DNS can't be
# switched mid-request), at most 3 redirects, each checked the same way, and capped sizes.
# Only real PNG, JPEG, GIF, WebP or ICO bytes are kept (no SVG: it can carry scripts).
class LogoFetcher
  class Blocked < StandardError; end

  Result = Struct.new(:data, :content_type, :source_url)

  MAX_IMAGE = 512 * 1024
  MAX_PAGE = 1024 * 1024
  MIN_SIZE = 32 # px; smaller icons look worse than initials when scaled up
  GOOD_SIZE = 64 # px; a smaller icon is kept only if no later candidate is at least this big
  SRCSET_WIDTH = 256 # px; from a srcset, the smallest copy at least this wide
  TIMEOUT = 5
  MAX_REDIRECTS = 3
  PRIVATE_RANGES = %w[
    0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.0.0.0/24
    192.168.0.0/16 198.18.0.0/15 224.0.0.0/3 ::/128 ::1/128 fc00::/7 fe80::/10 ::ffff:0:0/96
  ].map { |r| IPAddr.new(r) }.freeze

  # http: and resolver: can be swapped in tests.
  def initialize(site_url, http: nil, resolver: ->(host) { Resolv.getaddresses(host) })
    @site = URI.parse(site_url)
    @http = http || method(:get)
    @resolver = resolver
  end

  # The first candidate at least GOOD_SIZE wide (or of unknown size); else the first small one that passed.
  # One failing candidate (too big, timed out) moves on to the next instead of ending the search.
  def call
    small = nil
    candidates.each do |url|
      body, = fetch(url, MAX_IMAGE)
      next unless body
      type = self.class.image_type(body) or next
      size = self.class.pixel_size(body, type)
      next if size && size < MIN_SIZE
      result = Result.new(body, type, url)
      return result unless size && size < GOOD_SIZE
      small ||= result
    end
    small
  rescue StandardError => e
    Rails.logger.info("Logo fetch failed for #{@site}: #{e.class}: #{e.message}")
    small
  end

  # Icon URLs from the home page, biggest first, then /favicon.ico, then the logo image on the page
  # (some sites, e.g. Shopify stores without a favicon set, have only that), then the og:image.
  def candidates
    html, _, final = fetch(@site.to_s, MAX_PAGE)
    html = html&.force_encoding("UTF-8")&.scrub
    base = final || @site
    icons = html ? self.class.icon_links(html, base) : []
    logos = html ? self.class.logo_images(html, base) : []
    shares = html ? self.class.share_images(html, base) : []
    (icons + [ URI.join(@site, "/favicon.ico").to_s ] + logos + shares).map { |u| self.class.full_size(u) }.uniq.first(8)
  end

  def self.tag_attrs(tag)
    tag.scan(/([\w-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))/).to_h { |k, *v| [ k.downcase, CGI.unescapeHTML(v.compact.first.to_s) ] }
  end

  # Shopify's CDN resizes from query params, and themes ask for a 32px favicon: ask for 256px instead.
  def self.full_size(url)
    uri = URI.parse(url)
    return url unless uri.path.to_s.include?("/cdn/shop/")
    params = URI.decode_www_form(uri.query.to_s).reject { |k, _| %w[width height crop].include?(k) }
    uri.query = URI.encode_www_form(params + [ [ "width", "256" ] ])
    uri.to_s
  rescue URI::Error, ArgumentError
    url
  end

  # The first <img> that says "logo" in its class, id, alt text or file name (the site header's logo),
  # skipping svg and data: URLs. Lazy-loaded images keep the real URL in data-src.
  def self.logo_images(html, base)
    html.scan(/<img\b[^>]*>/i).lazy.filter_map do |tag|
      attrs = tag_attrs(tag)
      src = [ attrs["src"], attrs["data-src"], attrs["data-lazy-src"] ].map { |v| v.to_s.strip }.find { |v| v.present? && !v.start_with?("data:") }
      file = src.to_s.split("?").first.to_s.split("/").last.to_s
      next unless "#{attrs['class']} #{attrs['id']} #{attrs['alt']} #{file}".match?(/logo/i)
      src = srcset_pick(attrs["srcset"].presence || attrs["data-srcset"]) || src
      next if src.blank? || src.match?(/\.svg(\?|\z)/i)
      URI.join(base.to_s, src).to_s
    rescue URI::Error
      nil
    end.first(1)
  end

  # From "a.png 150w, b.png 300w, c.png 2048w": the smallest copy at least SRCSET_WIDTH wide, else the widest.
  # Saves fetching a 2 MB original when the page offers a small copy.
  def self.srcset_pick(srcset)
    sizes = srcset.to_s.split(/,\s+/).filter_map do |entry|
      url, width = entry.strip.split(/\s+/, 2)
      [ width.to_s[/\A(\d+)w\z/, 1].to_i, url ] if url.present? && !url.start_with?("data:")
    end
    return if sizes.empty?
    (sizes.select { |w, _| w >= SRCSET_WIDTH }.min_by(&:first) || sizes.max_by(&:first)).last
  end

  # The page's share picture (og:image, twitter:image): a last resort, it is often a wide banner.
  def self.share_images(html, base)
    html.scan(/<meta\b[^>]*>/i).filter_map do |tag|
      attrs = tag_attrs(tag)
      next unless %w[og:image og:image:url og:image:secure_url twitter:image].include?((attrs["property"] || attrs["name"]).to_s.downcase)
      src = attrs["content"].to_s.strip
      next if src.empty? || src.start_with?("data:") || src.match?(/\.svg(\?|\z)/i)
      URI.join(base.to_s, src).to_s
    rescue URI::Error
      nil
    end.first(1)
  end

  def self.icon_links(html, base)
    html.scan(/<link\b[^>]*>/i).filter_map do |tag|
      attrs = tag_attrs(tag)
      rel = attrs["rel"].to_s.downcase.split
      next unless rel.include?("icon") || rel.any? { |r| r.start_with?("apple-touch-icon") }
      href = attrs["href"].to_s.strip
      next if href.empty? || href.start_with?("data:") || href.match?(/\.svg(\?|\z)/i) || attrs["type"].to_s.include?("svg")
      size = attrs["sizes"].to_s[/\d+/].to_i
      size = 180 if size.zero? && rel.any? { |r| r.start_with?("apple-touch-icon") }
      [ size, URI.join(base.to_s, href).to_s ]
    rescue URI::Error
      nil
    end.sort_by { |size, _| -size }.map(&:last)
  end

  def self.image_type(data)
    data = data.b
    if data.start_with?("\x89PNG".b) then "image/png"
    elsif data.start_with?("\xFF\xD8\xFF".b) then "image/jpeg"
    elsif data.start_with?("GIF8".b) then "image/gif"
    elsif data.start_with?("RIFF".b) && data[8, 4] == "WEBP" then "image/webp"
    elsif data.start_with?("\x00\x00\x01\x00".b) then "image/x-icon"
    end
  end

  # Width in pixels where it's cheap to read; nil when unknown.
  def self.pixel_size(data, type)
    data = data.b
    case type
    when "image/png" then data[16, 4]&.unpack1("N")
    when "image/gif" then data[6, 2]&.unpack1("v")
    when "image/x-icon"
      count = data[4, 2].unpack1("v").to_i
      (0...[ count, 32 ].min).filter_map { |i| (w = data.getbyte(6 + 16 * i)) && (w.zero? ? 256 : w) }.max
    end
  end

  def self.public_address?(ip)
    addr = IPAddr.new(ip)
    PRIVATE_RANGES.none? { |range| range.family == addr.family && range.include?(addr) }
  rescue IPAddr::Error
    false
  end

  # A public address for host, or Blocked. Every address must be public, not just the first.
  def resolve!(host)
    addrs = @resolver.call(host)
    raise Blocked, "#{host} does not resolve" if addrs.empty?
    raise Blocked, "#{host} is not public" unless addrs.all? { |a| self.class.public_address?(a) }
    addrs.find { |a| a.include?(".") } || addrs.first
  end

  private

  def fetch(url, limit)
    @http.call(url, limit)
  rescue Blocked, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse, URI::Error, IOError => e
    Rails.logger.info("Logo fetch skipped #{url}: #{e.class}: #{e.message}")
    nil
  end

  # [body, content_type, final_url], or nil on a non-200 answer. An HTML page is kept whatever its status:
  # a site in maintenance mode answers 503 but its page still shows the logo.
  def get(url, limit)
    uri = URI.parse(url)
    (MAX_REDIRECTS + 1).times do
      raise Blocked, "bad url #{uri}" unless %w[http https].include?(uri.scheme) && [ 80, 443 ].include?(uri.port) && uri.host.present?

      http = Net::HTTP.new(uri.host, uri.port)
      http.ipaddr = resolve!(uri.host)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = http.read_timeout = http.ssl_timeout = TIMEOUT

      request = Net::HTTP::Get.new(uri.request_uri, "User-Agent" => "RankzyLogoFetcher/1.0 (+https://rankzy)", "Accept" => "*/*")
      outcome = http.start do
        http.request(request) do |res|
          if res.is_a?(Net::HTTPRedirection) && res["location"]
            break [ :redirect, URI.join(uri, res["location"]) ]
          end
          break nil unless res.is_a?(Net::HTTPSuccess) || res.content_type.to_s.include?("html")

          # A page only needs its <head> and header, so a big one is cut at the limit; an image must fit.
          html = res.content_type.to_s.include?("html")
          body = +"".b
          res.read_body do |chunk|
            body << chunk
            next if body.bytesize <= limit
            raise Blocked, "#{uri} is over #{limit} bytes" unless html
            body = body.byteslice(0, limit)
            break
          end
          break [ body, res.content_type, uri.to_s ]
        end
      end
      return outcome unless outcome&.first == :redirect

      uri = outcome.last
    end
    nil
  end
end
