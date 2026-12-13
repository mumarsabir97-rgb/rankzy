module Admin
  class BaseController < ApplicationController
    # How long a sign-in lasts before the admin has to enter the password again.
    SESSION_TTL = 12.hours

    layout "admin"
    before_action :ensure_admin_configured
    before_action :require_admin!
    skip_after_action :record_visit
    helper_method :admin_signed_in?

    private

    def expected_admin_user
      ENV.fetch("ADMIN_USER", "admin")
    end

    # In production the admin stays locked until ADMIN_PASSWORD is set.
    def expected_admin_password
      ENV["ADMIN_PASSWORD"].presence || (Rails.env.production? ? nil : "password")
    end

    def ensure_admin_configured
      head(:forbidden) if expected_admin_password.nil?
    end

    def require_admin!
      return if admin_signed_in?

      session[:admin_return_to] = request.fullpath if request.get?
      redirect_to admin_login_path
    end

    def admin_signed_in?
      admin = session[:admin]
      admin.is_a?(Hash) &&
        ActiveSupport::SecurityUtils.secure_compare(admin["key"].to_s, admin_credentials_key) &&
        Time.zone.at(admin["at"].to_i) > SESSION_TTL.ago
    end

    def sign_in_admin
      reset_session # new session id on sign-in, so an old one can't be reused
      session[:admin] = { "key" => admin_credentials_key, "at" => Time.current.to_i }
    end

    # Tied to the current user name and password: changing ADMIN_PASSWORD signs every admin out.
    def admin_credentials_key
      secret = Rails.application.key_generator.generate_key("admin session")
      OpenSSL::HMAC.hexdigest("SHA256", secret, "#{expected_admin_user}\0#{expected_admin_password}")
    end
  end
end
