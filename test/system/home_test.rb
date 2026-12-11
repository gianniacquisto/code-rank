require "application_system_test_case"

class HomeSystemTest < ApplicationSystemTestCase
  setup do
    author = users(:one)
    author.update!(created_at: 1.year.ago, name: "User One")
    post = author.posts.create!(title: "How we deploy", body: "b", summary: "One box.", technologies: [ technologies(:rails) ], topics: [ topics(:web_dev) ])
    assert post.publish
  end

  test "a guest on the home page reaches the posts and the topics" do
    visit root_path

    assert_selector "h1", text: "Architecture decisions, written down by the people who made them."
    assert_selector ".post-list h3 a", text: "How we deploy"
    assert_selector ".post-list .post-technologies a", text: "rails"
    assert_selector ".topic-list .topic-row", text: "Web dev 1 post"
    take_screenshot

    click_link "more --all"
    assert_selector "h1", text: "Posts"
    within("nav") { click_link "Topics" }
    assert_selector "h1", text: "Topics"
    click_link "Web dev"
    assert_selector ".post-list h3 a", text: "How we deploy"
  end

  test "the header's mcp link scrolls to the connect block" do
    visit root_path
    within("nav") { click_link "MCP" }

    page.document.synchronize { raise Capybara::ExpectationNotMet, "no hash yet" unless evaluate_script("location.hash") == "#connect-your-agent" }
    assert_selector "#connect-your-agent h2", text: "Connect your agent"
    assert evaluate_script("document.querySelector('#connect-your-agent').getBoundingClientRect().top < window.innerHeight")
  end

  test "a guest reaches the licences from the footer" do
    visit root_path
    within("footer") { click_link "Licences" }

    assert_selector "h1", text: "Licences"
    take_screenshot
  end

  test "the nav and home page fit a 375px screen, signed in too" do
    # Headless Chrome keeps its window wider than 375px, so the viewport is emulated.
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 375, height: 800, deviceScaleFactor: 1, mobile: false)
    admin = users(:two)
    admin.update!(role: "admin")
    mock_github(uid: "1002", username: "user-two", avatar_url: "/icon.png")

    visit new_session_path
    within("main") { click_button "Sign in with GitHub" }

    assert_selector "nav a", text: "Admin"
    assert_equal 375, evaluate_script("window.innerWidth")
    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, 375
    take_screenshot
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
