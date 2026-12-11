require "application_system_test_case"

class AdminTechnologiesSystemTest < ApplicationSystemTestCase
  test "an admin edits a technology" do
    admin = User.create!(role: "admin", username: "the-admin")
    admin.identities.create!(provider: "github", uid: "9000")
    mock_github(uid: "9000", username: "the-admin", avatar_url: "/icon.png")

    visit new_session_path
    within("main") { click_button "Sign in with GitHub" }
    click_link "Admin"
    within("main") { click_link "Technologies" }
    within("#technologies tr", text: "django") { click_link "Edit" }
    fill_in "Description", with: "The web framework for perfectionists."
    fill_in "Homepage (https)", with: "https://www.djangoproject.com"
    click_button "Update Technology"

    assert_selector ".flash-notice", text: "Technology saved."
    assert_field "Description", with: "The web framework for perfectionists."
    take_screenshot

    click_link "View public page"
    assert_selector ".technology-description", text: "The web framework for perfectionists."
  end
end
