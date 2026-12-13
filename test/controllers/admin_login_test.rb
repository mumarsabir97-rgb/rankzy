require "test_helper"

class AdminLoginTest < ActionDispatch::IntegrationTest
  setup { ENV["ADMIN_PASSWORD"] = "secret" }

  test "admin pages send you to the login page, then back where you were" do
    get admin_listings_path(q: "x")
    assert_redirected_to admin_login_path

    get admin_login_path
    assert_response :success
    assert_select "input[type=password][name=password]"

    sign_in_admin
    assert_redirected_to admin_listings_path(q: "x")
    follow_redirect!
    assert_response :success
    assert_select "button", "Sign out"
  end

  test "a wrong password is refused" do
    sign_in_admin(password: "nope")
    assert_response :unprocessable_content
    assert_match "Wrong username or password", response.body
    get admin_root_path
    assert_redirected_to admin_login_path
  end

  test "signing out ends the session" do
    sign_in_admin
    get admin_root_path
    assert_response :success
    delete admin_logout_path
    assert_redirected_to admin_login_path
    get admin_root_path
    assert_redirected_to admin_login_path
  end

  test "changing the password signs admins out" do
    sign_in_admin
    ENV["ADMIN_PASSWORD"] = "changed"
    get admin_root_path
    assert_redirected_to admin_login_path
  end

  test "sessions expire" do
    sign_in_admin
    travel Admin::BaseController::SESSION_TTL + 1.minute do
      get admin_root_path
      assert_redirected_to admin_login_path
    end
  end

  test "never redirects off-site after login" do
    get "/admin//evil.example"
    sign_in_admin
    assert_redirected_to admin_root_path
  end
end
