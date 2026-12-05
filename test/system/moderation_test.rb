require "application_system_test_case"

# The admin forms as a browser sends them, through Turbo and under the Content Security Policy.
class ModerationSystemTest < ApplicationSystemTestCase
  test "an admin removes and restores a post, then suspends and unsuspends its author" do
    admin = User.create!(role: "admin", username: "the-admin")
    admin.identities.create!(provider: "github", uid: "9000")
    published = users(:one).posts.create!(title: "Our queue", body: "Prose.")
    assert published.publish
    mock_github(uid: "9000", username: "the-admin", avatar_url: "/icon.png")

    visit new_session_path
    within("main") { click_button "Sign in with GitHub" }
    click_link "Admin"
    within("#recent-posts") { click_link "Remove" }
    fill_in "Reason for removal", with: "Advertising."
    click_button "Remove post"

    assert_selector ".flash-notice", text: "Post removed."
    assert_selector ".moderation-history", text: "Advertising."
    click_button "Restore post"
    assert_selector ".flash-notice", text: "Post restored."

    click_link "Back to admin"
    within("#recent-signups tr", text: "user-one") { click_link "Suspend" }
    fill_in "Reason for suspension", with: "Spam account."
    click_button "Suspend user"
    assert_selector ".flash-notice", text: "User suspended."

    click_link "Back to admin"
    assert_selector "#suspended-users", text: "user-one"
    take_screenshot

    within("#suspended-users") { click_link "Unsuspend" }
    click_button "Unsuspend user"
    assert_selector ".flash-notice", text: "User unsuspended."
    assert published.reload.publicly_visible?
  end
end
