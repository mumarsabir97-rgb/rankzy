# All bidding rules live here, as plain Ruby with no Rails dependencies,
# so they are easy to test and to change. Amounts are whole Pakistani rupees.
class BidRules
  MIN_CLAIM  = 1_000       # cheapest possible listing
  STEP       = 100         # stepper increment and rounding unit
  MIN_RAISE  = 100         # a raise must add at least this much
  TOP_MARGIN = 500         # taking #1 needs this much more than the current #1
  MAX_TOTAL  = 10_000_000  # sanity cap per listing

  Result = Struct.new(:ok, :error, keyword_init: true) do
    def ok? = ok
  end

  class << self
    # other_totals: totals of every other active listing, sorted high to low.
    def validate(new_total:, current_total: 0, other_totals: [])
      return failure("Enter a whole rupee amount.") unless new_total.is_a?(Integer)
      return failure("The minimum total is #{pkr(MIN_CLAIM)}.") if new_total < MIN_CLAIM
      return failure("The maximum total is #{pkr(MAX_TOTAL)}.") if new_total > MAX_TOTAL

      if current_total.positive? && new_total < current_total + MIN_RAISE
        return failure("Your new total must be at least #{pkr(current_total + MIN_RAISE)} (#{pkr(MIN_RAISE)} more than now).")
      end

      top = other_totals.first
      already_first = top.nil? || current_total > top
      if top && !already_first && new_total > top && new_total < top + TOP_MARGIN
        return failure("To take #1 you need at least #{pkr(top + TOP_MARGIN)}, which is #{pkr(TOP_MARGIN)} more than the current #1.")
      end

      Result.new(ok: true)
    end

    # Rank a new total would land at. Ties go to the older listing, so a tie counts against you.
    def rank_for(total, other_totals)
      other_totals.count { |o| o >= total } + 1
    end

    # Cheapest total that takes rank `rank`, given everyone else's totals (high to low).
    def min_for_rank(rank, other_totals)
      rank = [ rank.to_i, 1 ].max
      holder = other_totals[rank - 1]
      return MIN_CLAIM if holder.nil?

      top = other_totals.first
      price = rank == 1 ? holder + TOP_MARGIN : ceil_to_step(holder + 1)
      # Beating #1 by less than the margin is not allowed, so jump straight to the #1 price.
      price = top + TOP_MARGIN if rank > 1 && price > top && price < top + TOP_MARGIN
      [ price, MIN_CLAIM ].max
    end

    def ceil_to_step(n)
      ((n + STEP - 1) / STEP) * STEP
    end

    def pkr(n)
      "Rs #{n.to_i.to_s.reverse.scan(/\d{1,3}/).join(",").reverse}"
    end

    private

    def failure(message)
      Result.new(ok: false, error: message)
    end
  end
end
