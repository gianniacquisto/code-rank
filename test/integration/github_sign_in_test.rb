require "test_helper"

class GithubSignInTest < ActionDispatch::IntegrationTest
  test "a suspended user cannot sign in, by their identity or by their email" do
    user = users(:one)
    user.update!(suspended_at: Time.current)

    mock_github(uid: "1001")
    assert_no_difference([ "Session.count", "User.count" ]) { sign_in_with_github }
    assert_redirected_to new_session_path
    assert_equal "This account is suspended.", flash[:alert]
    get new_post_path
    assert_redirected_to new_session_path

    mock_github(uid: "5555", emails: [ { email: user.email_address, primary: true, verified: true } ])
    assert_no_difference([ "Session.count", "User.count" ]) { sign_in_with_github }
    assert_equal "This account is suspended.", flash[:alert]
  end

  test "a new GitHub user gets one account and one identity, as a member, and is signed in" do
    mock_github(uid: 42, emails: [ { email: "Octo@Example.com", primary: true, verified: true } ])

    assert_difference [ "User.count", "Identity.count", "Session.count" ], 1 do
      sign_in_with_github
    end

    user = Identity.find_by!(provider: "github", uid: "42").user
    assert_equal "member", user.role
    assert_equal "octocat", user.username
    assert_equal "The Octocat", user.name
    assert_equal "https://avatars.example.com/octocat", user.avatar_url
    assert_equal "octo@example.com", user.email_address
    assert_equal user, Session.last.user

    assert_redirected_to root_url
    follow_redirect!
    assert_select "nav button", "Sign out"
    assert_select "nav button", { text: "Sign in with GitHub", count: 0 }
  end

  test "a returning identity signs in to the same user and refreshes what GitHub says about it" do
    user = users(:one)
    user.update!(role: "admin")
    mock_github(uid: "1001", username: "renamed", name: "New Name", avatar_url: "https://avatars.example.com/new",
      emails: [ { email: "other@example.com", primary: true, verified: true } ])

    assert_no_difference [ "User.count", "Identity.count" ] do
      sign_in_with_github
    end

    user.reload
    assert_equal user, Session.last.user
    assert_equal [ "renamed", "New Name", "https://avatars.example.com/new" ], [ user.username, user.name, user.avatar_url ]
    assert_equal "one@example.com", user.email_address
    assert_equal "admin", user.role
  end

  test "a verified email that matches an account links to it and ends its old sessions" do
    user = users(:one)
    user.identities.destroy_all
    old_session = user.sessions.create!
    mock_github(uid: 77, emails: [
      { email: "unrelated@example.com", primary: false, verified: true },
      { email: "ONE@example.com", primary: true, verified: true }
    ])

    assert_no_difference "User.count" do
      sign_in_with_github
    end

    assert_equal user, Identity.find_by!(uid: "77").user
    assert_not Session.exists?(old_session.id)
    assert_equal [ user ], Session.all.map(&:user)
  end

  test "an unverified email neither links nor is stored" do
    mock_github(uid: 78, emails: [ { email: "one@example.com", primary: true, verified: false } ])

    assert_difference "User.count", 1 do
      sign_in_with_github
    end

    user = Identity.find_by!(uid: "78").user
    assert_not_equal users(:one), user
    assert_nil user.email_address
  end

  test "an account without any email still signs in" do
    mock_github(uid: 79, emails: [])

    assert_difference [ "User.count", "Session.count" ], 1 do
      sign_in_with_github
    end

    assert_nil Identity.find_by!(uid: "79").user.email_address
  end

  test "a failed sign-in lands on the sign-in page with an alert and the button" do
    OmniAuth.config.mock_auth[:github] = :invalid_credentials

    assert_no_difference [ "User.count", "Session.count" ] do
      sign_in_with_github
      follow_redirect!
    end

    assert_redirected_to new_session_path
    follow_redirect!
    assert_select "div.flash-alert", "GitHub sign-in did not complete. Try again."
    assert_select "main button", "Sign in with GitHub"
    assert_select "input[type=email], input[type=password]", false
  end

  test "a request without the authenticity token is refused" do
    mock_github(uid: 80)
    forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    assert_no_difference [ "User.count", "Session.count" ] do
      post "/auth/github"
    end

    assert_redirected_to %r{/auth/failure\?message=}
  ensure
    ActionController::Base.allow_forgery_protection = forgery_protection
  end

  test "sign out destroys the session" do
    login_as users(:one)

    assert_difference "Session.count", -1 do
      delete session_path
    end

    assert_redirected_to technologies_path
    follow_redirect!
    assert_select "nav button", "Sign in with GitHub"
  end

  test "the password and registration pages are gone" do
    [ "/passwords/new", "/users/new" ].each do |path|
      get path
      assert_response :not_found, path
    end
  end
end
