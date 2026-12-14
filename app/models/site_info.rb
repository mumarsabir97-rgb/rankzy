# Who runs the site, as shown on the terms, privacy and refund pages. Set these in production:
#
#   LEGAL_NAME     The registered company that sells the listings, e.g. "Example Technologies (Pvt) Ltd"
#   LEGAL_COUNTRY  Where it is registered (default Pakistan)
#   SUPPORT_EMAIL  Where refund and privacy requests go (default support@rankzy.live)
module SiteInfo
  POLICY_DATE = Date.new(2026, 12, 15) # bump when the terms, privacy or refund pages change

  module_function

  def legal_name = ENV["LEGAL_NAME"].presence || "Rankzy"
  def legal_country = ENV["LEGAL_COUNTRY"].presence || "Pakistan"
  def support_email = ENV["SUPPORT_EMAIL"].presence || "support@rankzy.live"
end
