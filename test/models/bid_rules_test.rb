require "minitest/autorun"
require_relative "../../app/models/bid_rules"

# Pure Ruby, no Rails needed: ruby test/models/bid_rules_test.rb
class BidRulesTest < Minitest::Test
  def test_minimum_claim
    refute BidRules.validate(new_total: 999).ok?
    assert BidRules.validate(new_total: 1_000).ok?
  end

  def test_rejects_non_integers
    refute BidRules.validate(new_total: nil).ok?
    refute BidRules.validate(new_total: "5000").ok?
  end

  def test_maximum
    refute BidRules.validate(new_total: BidRules::MAX_TOTAL + 1).ok?
  end

  def test_taking_first_needs_margin
    others = [ 10_000, 5_000 ]
    refute BidRules.validate(new_total: 10_001, other_totals: others).ok?
    refute BidRules.validate(new_total: 10_499, other_totals: others).ok?
    assert BidRules.validate(new_total: 10_500, other_totals: others).ok?
  end

  def test_tying_first_is_allowed_and_lands_second
    others = [ 10_000 ]
    assert BidRules.validate(new_total: 10_000, other_totals: others).ok?
    assert_equal 2, BidRules.rank_for(10_000, others)
  end

  def test_current_first_can_raise_by_small_amount
    # Already #1 with 10,000; #2 has 9,900. Raising to 10,100 is fine.
    assert BidRules.validate(new_total: 10_100, current_total: 10_000, other_totals: [ 9_900 ]).ok?
  end

  def test_raise_must_add_minimum
    refute BidRules.validate(new_total: 5_050, current_total: 5_000).ok?
    assert BidRules.validate(new_total: 5_100, current_total: 5_000).ok?
  end

  def test_rank_for
    others = [ 9_000, 5_000, 2_000 ]
    assert_equal 1, BidRules.rank_for(9_001, others)
    assert_equal 2, BidRules.rank_for(9_000, others)
    assert_equal 3, BidRules.rank_for(4_999, others)
    assert_equal 4, BidRules.rank_for(1_000, others)
  end

  def test_min_for_rank
    others = [ 9_000, 5_000, 2_000 ]
    assert_equal 9_500, BidRules.min_for_rank(1, others)
    assert_equal 5_100, BidRules.min_for_rank(2, others)
    assert_equal 2_100, BidRules.min_for_rank(3, others)
    assert_equal 1_000, BidRules.min_for_rank(4, others)
    assert_equal 1_000, BidRules.min_for_rank(1, [])
  end

  def test_min_for_rank_prices_always_pass_validation
    others = [ 9_000, 8_950, 5_000, 1_000 ]
    (1..5).each do |rank|
      price = BidRules.min_for_rank(rank, others)
      assert BidRules.validate(new_total: price, other_totals: others).ok?, "rank #{rank} price #{price} should be valid"
    end
  end

  def test_min_for_rank_two_when_top_two_are_close
    # #2 needs > 9,000 but anything between 9,001 and 9,499 is forbidden, so the price jumps to #1's price.
    others = [ 9_000, 9_000 ]
    assert_equal 9_500, BidRules.min_for_rank(2, others)
  end

  def test_pkr_format
    assert_equal "Rs 1,000", BidRules.pkr(1_000)
    assert_equal "Rs 12,345,678", BidRules.pkr(12_345_678)
    assert_equal "Rs 500", BidRules.pkr(500)
  end
end
