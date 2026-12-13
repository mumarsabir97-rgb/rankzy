module Admin
  class SessionsController < BaseController
    skip_before_action :require_admin!, only: %i[new create]

    rate_limit to: 10, within: 5.minutes, only: :create,
               with: -> { redirect_to admin_login_path, alert: "Too many attempts. Try again in a few minutes." }

    def new
      redirect_to admin_root_path if admin_signed_in?
    end

    def create
      user_ok = ActiveSupport::SecurityUtils.secure_compare(params[:username].to_s, expected_admin_user)
      pass_ok = ActiveSupport::SecurityUtils.secure_compare(params[:password].to_s, expected_admin_password)

      if user_ok & pass_ok
        return_to = session[:admin_return_to]
        sign_in_admin
        redirect_to safe_return_path(return_to)
      else
        flash.now[:alert] = "Wrong username or password."
        render :new, status: :unprocessable_content
      end
    end

    def destroy
      reset_session
      redirect_to admin_login_path, notice: "Signed out."
    end

    private

    # Only send the admin back to a page inside /admin.
    def safe_return_path(path)
      path.is_a?(String) && path.start_with?("/admin") && !path.start_with?("//") ? path : admin_root_path
    end
  end
end
