ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "support/paddle_test_helper"

module ActiveSupport
  class TestCase
    def create_listing(name: "Test Product", url: nil, total: 0, **attrs)
      listing = Listing.create!(
        { name: name, tagline: "A test product", url: url || "#{name.parameterize}.pk",
          category: "SaaS", contact_email: "owner@example.com" }.merge(attrs)
      )
      credit(listing, total) if total.positive?
      listing.reload
    end

    def credit(listing, amount)
      payment = listing.payments.create!(amount: amount, kind: listing.total_amount.zero? ? "claim" : "topup")
      payment.approve!
      payment
    end
  end
end

class ActionDispatch::IntegrationTest
  def sign_in_admin(username: "admin", password: ENV.fetch("ADMIN_PASSWORD"))
    post admin_login_path, params: { username: username, password: password }
  end
end
