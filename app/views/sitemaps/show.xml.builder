xml.instruct!
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  xml.url { xml.loc root_url; xml.changefreq "hourly"; xml.priority "1.0" }
  [ pricing_url, rules_url, faq_url, terms_url, privacy_url, refunds_url, service_policy_url, contact_url, new_listing_url ].each do |loc|
    xml.url { xml.loc loc; xml.changefreq "monthly" }
  end
  @listings.each do |l|
    xml.url { xml.loc listing_url(l); xml.lastmod l.updated_at.to_date.iso8601 }
  end
end
