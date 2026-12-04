require "test_helper"

class SessionExpiryTest < ActionDispatch::IntegrationTest
  setup do
    login_as users(:one)
    @session = Session.last
  end

  # The browser's cookie is still good here, so it is the server's own rule that answers.
  test "a session more than 30 days idle is sent to sign-in and its row is gone" do
    @session.update_column(:updated_at, 31.days.ago)

    get new_technology_path

    assert_redirected_to new_session_path
    assert_not Session.exists?(@session.id)
  end

  test "after 31 days without a request the visitor has to sign in again" do
    travel 31.days do
      get new_technology_path

      assert_redirected_to new_session_path
    end
  end

  test "a session idle for 2 days is refreshed, and so is its cookie" do
    travel 2.days do
      get new_technology_path

      assert_response :success
      assert_in_delta Time.current, @session.reload.updated_at, 1.second
      cookie = Array(response.headers["Set-Cookie"]).join("\n")[/^session_id=.*$/]
      assert cookie, "expected the session cookie to be set again"
      assert_in_delta 30.days.from_now, Time.httpdate(cookie[/expires=([^;]+)/i, 1]), 5.seconds
    end
  end

  test "a session in use does not expire" do
    travel(20.days) { get new_technology_path }
    travel 40.days do
      get new_technology_path

      assert_response :success
    end
  end

  test "a session idle for 1 hour is not written" do
    written_at = @session.updated_at

    travel 1.hour do
      get new_technology_path

      assert_response :success
      assert_equal written_at, @session.reload.updated_at
      assert_no_match(/^session_id=/, Array(response.headers["Set-Cookie"]).join("\n"))
    end
  end

  test "signing in after a form post met an expired session does not return to the form's action" do
    @session.update_column(:updated_at, 31.days.ago)
    post technology_stars_path(technology_id: technologies(:react).id)
    assert_redirected_to new_session_path

    sign_in_with_github

    assert_redirected_to root_url
  end
end
