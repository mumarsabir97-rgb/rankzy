# The named packages on /pricing. Each is a listing total (or a rule) on the same leaderboard:
# a bigger total means a higher place. "Buy" opens the claim form with the amount filled in.
ServicePackage = Struct.new(:name, :price, :price_note, :summary, :amount, keyword_init: true) do
  def fixed? = !price.nil?
end

class ServicePackage
  ALL = [
    new(name: "Starter listing", price: 1_000, amount: 1_000,
        summary: "Your product on the public board with name, logo, tagline, category and website link. The lowest entry price."),
    new(name: "Basic", price: 2_500, amount: 2_500,
        summary: "A listing with a Rs 2,500 total, placing you above every Starter listing."),
    new(name: "Standard", price: 5_000, amount: 5_000,
        summary: "A Rs 5,000 total for a stronger position in your category and on the main board."),
    new(name: "Plus", price: 10_000, amount: 10_000,
        summary: "A Rs 10,000 total for a place higher up the board, where more visitors see it."),
    new(name: "Featured", price: 25_000, amount: 25_000,
        summary: "A Rs 25,000 total, aimed at the top of the board for launches and campaigns."),
    new(name: "Premium", price: 50_000, amount: 50_000,
        summary: "A Rs 50,000 total for a lasting place near the top that's costly to outbid."),
    new(name: "Take #1", price: nil, price_note: "#1's total + Rs 500",
        summary: "The top spot on the board. The claim form shows the exact price before you pay."),
    new(name: "Move up (raise)", price: nil, price_note: "from Rs 100",
        summary: "Add to an existing listing's total to climb the board. You pay only the difference."),
  ].freeze
end
