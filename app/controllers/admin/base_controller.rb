module Admin
  class BaseController < ApplicationController
    layout "admin"
    before_action :authenticate_admin!
    skip_after_action :record_visit

    private

    def authenticate_admin!
      expected_user = ENV.fetch("ADMIN_USER", "admin")
      expected_pass = ENV["ADMIN_PASSWORD"].presence || (Rails.env.production? ? nil : "password")
      return head(:forbidden) if expected_pass.nil?

      authenticate_or_request_with_http_basic("Rankzy admin") do |user, pass|
        ActiveSupport::SecurityUtils.secure_compare(user, expected_user) &
          ActiveSupport::SecurityUtils.secure_compare(pass, expected_pass)
      end
    end
  end
end
