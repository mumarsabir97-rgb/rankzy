require "zlib"

module ApplicationHelper
  def pkr(amount)
    "Rs #{number_with_delimiter(amount.to_i)}"
  end

  # Compact rupees for tight spaces: Rs 950, Rs 4,500, Rs 42.8k, Rs 1.2M.
  def pkr_short(amount)
    n = amount.to_i
    if n >= 1_000_000 then "Rs #{(n / 1_000_000.0).round(1).to_s.delete_suffix('.0')}M"
    elsif n >= 10_000 then "Rs #{(n / 1_000.0).round(1).to_s.delete_suffix('.0')}k"
    else pkr(n)
    end
  end

  def board_path_for(board: @board, category: @category, q: @q, page: nil)
    root_path({ board: (board == "today" ? "today" : nil), category: category, q: q, page: page }.compact)
  end

  # Header link; marks the current page for styling and screen readers.
  def nav_link(label, path, active)
    link_to label, path, class: ("active" if active), aria: { current: ("page" if active) }
  end

  def status_badge(status)
    tag.span(status.to_s.humanize, class: "badge badge-#{status}")
  end

  # The one relative-time format used across the site: "just now", "5m ago", "3h ago", "2d ago".
  def short_ago(time)
    seconds = (Time.current - time).to_i
    if seconds < 60 then "just now"
    elsif seconds < 3600 then "#{seconds / 60}m ago"
    elsif seconds < 86_400 then "#{seconds / 3600}h ago"
    elsif seconds < 30 * 86_400 then "#{seconds / 86_400}d ago"
    elsif seconds < 365 * 86_400 then "#{seconds / (30 * 86_400)}mo ago"
    else "#{seconds / (365 * 86_400)}y ago"
    end
  end

  # short_ago in a <time> tag, with the full date and time (PKT) on hover.
  def ago_tag(time, **opts)
    tag.time(short_ago(time), datetime: time.iso8601, title: time.in_time_zone.strftime("%-d %b %Y, %-l:%M %p PKT"), **opts)
  end

  # ▲2 / ▼1 / NEW / – for the rank movement since midnight (see Listing.rank_changes).
  def rank_change_tag(change)
    case change
    when :new then tag.span("NEW", class: "move move-new", title: "Listed in the last 24 hours")
    when Hash
      from, to = change.values_at(:from, :to)
      return tag.span("–", class: "move move-flat", title: "No change since midnight (still ##{to})") if from == to

      up = from > to
      tag.span("#{up ? '▲' : '▼'}#{(from - to).abs}", class: "move #{up ? 'move-up' : 'move-down'}",
               title: "Was ##{from} at midnight, now ##{to}")
    else tag.span("–", class: "move move-flat", title: "No change today")
    end
  end

  # The listing's logo filling its tile (fitLogo in the layout picks the fit and the tile colour);
  # coloured initials when there is no logo or it fails to load.
  # The initials colour comes from the name, so it never changes for a listing.
  def avatar_for(listing, size: "md")
    hue = Zlib.crc32(listing.name.to_s) % 360
    words = listing.name.to_s.gsub(/([[:lower:]])([[:upper:]])/, '\1 \2').scan(/[[:alnum:]]+/) # "DostDesk" -> Dost Desk
    initials = words.first(2).map { |w| w[0] }.join.upcase.presence || "?"
    logo = if listing.logo_updated_at
      tag.img(src: logo_path(listing.slug, v: listing.logo_updated_at.to_i), alt: "", loading: "lazy", decoding: "async", onload: "window.fitLogo&&fitLogo(this)",
              onerror: "this.parentNode.classList.remove('has-logo');this.remove()")
    end
    tag.span(safe_join([ initials, logo ].compact), class: [ "avatar", "avatar-#{size}", ("has-logo" if logo) ],
             aria: { hidden: true }, style: "--h: #{hue}")
  end
end
