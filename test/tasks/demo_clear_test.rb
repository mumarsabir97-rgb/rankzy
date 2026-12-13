require "test_helper"
require "rake"

class DemoClearTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("demo:clear")
    @real = create_listing(name: "Real Shop", url: "realshop.pk", contact_email: "owner@gmail.com", total: 5_000)
    @demo_load = create_listing(name: "ChaiHub", url: "chaihub-demo.pk", contact_email: "owner1-abc@demo.rankzy.test", total: 2_000)
    @seed = create_listing(name: "Plot Pal", url: "plotpal-demo.pk", contact_email: "demo5@example.com", total: 1_000)
    # Looks a bit like demo data, but only one of the two marks: kept.
    @lookalike = create_listing(name: "Demo Day", url: "demoday-demo.pk", contact_email: "hello@demoday.pk", total: 1_000)
    Visit.insert_all([ { day: Date.current, visitor_hash: "demo-1", views: 1, created_at: Time.current, updated_at: Time.current },
                       { day: Date.current, visitor_hash: "a" * 32, views: 1, created_at: Time.current, updated_at: Time.current } ])
  end

  teardown { ENV.delete("CONFIRM") }

  def run_clear(confirm:)
    ENV["CONFIRM"] = confirm ? "1" : nil
    task = Rake::Task["demo:clear"]
    task.reenable
    capture_io { task.invoke }.first
  end

  test "without CONFIRM it only lists what it would delete" do
    out = run_clear(confirm: false)
    assert_match "2 listings", out
    assert_match "Nothing deleted", out
    assert_equal 4, Listing.count
    assert_equal 2, Visit.count
  end

  test "with CONFIRM it deletes demo:load and seed listings, their payments and demo visits, and nothing else" do
    run_clear(confirm: true)
    assert_equal [ @lookalike.id, @real.id ].sort, Listing.pluck(:id).sort
    assert_equal 0, Payment.where(listing_id: [ @demo_load.id, @seed.id ]).count
    assert_equal 2, Payment.count
    assert_equal [ "a" * 32 ], Visit.pluck(:visitor_hash)
  end
end
