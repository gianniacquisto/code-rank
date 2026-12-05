require "application_system_test_case"

class TopicsSystemTest < ApplicationSystemTestCase
  test "an author tags a post with a topic, and a guest finds it on the root topic's page" do
    mock_github(uid: "1001", username: "user-one", avatar_url: "/icon.png")

    visit new_session_path
    within("main") { click_button "Sign in with GitHub" }
    click_link "Write a post"
    fill_in "Title", with: "Which models we serve"
    fill_in "Summary", with: "Two small ones."
    fill_in "Body", with: "Prose."
    select "rails", from: "Technologies"
    check "LLMs"
    click_button "Save draft"
    click_link "Publish"
    check "accept_license"
    click_button "Publish"

    assert_selector ".flash-notice", text: "Published."
    path = current_path
    click_button "Sign out"
    assert_selector "nav button", text: "Sign in with GitHub"
    visit path

    within(".post-topics") { click_link "LLMs" }
    assert_selector "h1", text: "LLMs"
    click_link "AI"

    assert_selector "h1", text: "AI"
    assert_selector ".topic-posts h3 a", text: "Which models we serve"
    assert_selector ".topic-technologies a", text: "rails"
    take_screenshot
  end
end
