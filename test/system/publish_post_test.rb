require "application_system_test_case"

# The path stage 1 depends on, end to end: a stranger signs in with GitHub, writes
# a post that links a technology, publishes it and finds it on that technology's page.
class PublishPostSystemTest < ApplicationSystemTestCase
  test "a first-time GitHub user publishes a post with a [[ link and finds it on the technology page" do
    # No fixture identity has this uid, and with no email there is no user to match.
    mock_github(uid: "55001", username: "first-timer", name: "First Timer", avatar_url: "/icon.png")
    rails = technologies(:rails)
    title = "What a year of one database taught us"

    visit new_session_path
    assert_difference -> { User.count } do
      within("main") { click_button "Sign in with GitHub" }
      assert_link "Write a post"
    end

    click_link "Write a post"
    fill_in "Title", with: title
    body = find_field("Body")
    body.send_keys "We build it with [[rai"
    find("[role=option]", text: rails.name).click
    body.send_keys " and SQLite."
    assert_field "Body", with: "We build it with [[technology:#{rails.name}]] and SQLite."
    click_button "Save draft"

    assert_selector ".post-status", text: "Draft"
    click_link "Publish"
    check "I agree to publish my posts under CC BY 4.0"
    click_button "Publish"

    assert_selector ".flash-notice", text: "Published."
    within(".post-body") { click_link rails.name }

    assert_current_path technology_path(rails)
    assert_selector "h1", text: rails.name
    assert_link title, href: post_path(Post.find_by!(title: title))
    take_screenshot
  end
end
