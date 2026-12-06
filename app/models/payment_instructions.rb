# Where buyers send money in manual mode. Set these as environment variables.
# Any account left blank is simply not shown.
class PaymentInstructions
  Account = Struct.new(:key, :label, :value, keyword_init: true)

  DEV_DEFAULTS = {
    "PAY_ACCOUNT_TITLE" => "Rankzy Demo (set PAY_ACCOUNT_TITLE)",
    "PAY_RAAST_ID" => "03000000000",
    "PAY_JAZZCASH_NUMBER" => "0300-0000000",
    "PAY_EASYPAISA_NUMBER" => "0345-0000000",
    "PAY_BANK_IBAN" => "PK00 XXXX 0000 0000 0000 0000"
  }.freeze

  def self.title
    fetch("PAY_ACCOUNT_TITLE")
  end

  def self.accounts
    [
      Account.new(key: "raast", label: "Raast ID", value: fetch("PAY_RAAST_ID")),
      Account.new(key: "jazzcash", label: "JazzCash", value: fetch("PAY_JAZZCASH_NUMBER")),
      Account.new(key: "easypaisa", label: "Easypaisa", value: fetch("PAY_EASYPAISA_NUMBER")),
      Account.new(key: "bank", label: "Bank IBAN", value: fetch("PAY_BANK_IBAN"))
    ].select { |a| a.value.present? }
  end

  def self.fetch(key)
    ENV[key].presence || (Rails.env.production? ? nil : DEV_DEFAULTS[key])
  end
end
