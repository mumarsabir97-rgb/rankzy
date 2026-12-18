# Who runs the site, as shown on the terms, privacy, refund, service and contact pages. Set these in production:
#
#   LEGAL_NAME     The registered company that sells the listings, e.g. "Example Technologies (Pvt) Ltd"
#   LEGAL_COUNTRY  Where it is registered (default Pakistan)
#   SUPPORT_EMAIL  Where refund and privacy requests go (default support@rankzy.live)
#   SUPPORT_PHONE  Public contact number (default 0332 0569761)
#   ADDRESS        Business address (default Block L1, K Mall Plaza, Valencia Town, Lahore)
module SiteInfo
  POLICY_DATE = Date.new(2026, 12, 18) # bump when the terms, privacy, refund or service pages change

  module_function

  def legal_name = ENV["LEGAL_NAME"].presence || "Rankzy"
  def legal_country = ENV["LEGAL_COUNTRY"].presence || "Pakistan"
  def support_email = ENV["SUPPORT_EMAIL"].presence || "support@rankzy.live"
  def support_phone = ENV["SUPPORT_PHONE"].presence || "0332 0569761"
  def address = ENV["ADDRESS"].presence || "Block L1, K Mall Plaza, Valencia Town, Lahore"

  # 0332 0569761 -> +923320569761, for tel: links
  def phone_href = "tel:+92#{support_phone.gsub(/\D/, '').delete_prefix('92').delete_prefix('0')}"
end
