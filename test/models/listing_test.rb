require "test_helper"

class ListingTest < ActiveSupport::TestCase
  test "normalizes url and builds unique slugs" do
    a = create_listing(name: "Chai Code", url: "www.chaicode.pk/?ref=1")
    b = create_listing(name: "Chai Code", url: "chaicode2.pk")
    assert_equal "https://chaicode.pk", a.url
    assert_equal "chai-code", a.slug
    assert_equal "chai-code-2", b.slug
  end

  test "rejects whatsapp links" do
    listing = Listing.new(name: "X", tagline: "y", url: "wa.me/923001234567", category: "SaaS", contact_email: "a@b.pk")
    refute listing.valid?
    assert listing.errors[:url].any?
  end

  test "rank uses total then age" do
    old = create_listing(name: "Old", total: 5_000)
    travel 1.minute do
      @new = create_listing(name: "New", total: 5_000)
    end
    top = create_listing(name: "Top", total: 9_000)
    assert_equal 1, top.rank
    assert_equal 2, old.rank
    assert_equal 3, @new.rank
  end

  test "rank changes compare with midnight" do
    a = b = c = nil
    travel_to 2.days.ago do
      a = create_listing(name: "Alpha", total: 9_000)
      b = create_listing(name: "Beta", total: 5_000)
    end
    credit(b, 6_000)                           # Beta climbs past Alpha today
    c = create_listing(name: "Gamma", total: 1_000)

    changes = Listing.rank_changes
    assert_equal 1, changes[b.id]
    assert_equal(-1, changes[a.id])
    assert_equal :new, changes[c.id]
  end

  test "same url cannot be listed twice while active" do
    create_listing(name: "One", url: "same.pk", total: 1_000)
    dup = Listing.new(name: "Two", tagline: "t", url: "https://www.same.pk/", category: "SaaS", contact_email: "a@b.pk")
    refute dup.valid?
  end
end
