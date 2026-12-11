require "application_system_test_case"

class TechnologiesSystemTest < ApplicationSystemTestCase
  setup do
    author = users(:one)
    author.update!(created_at: 1.year.ago, name: "User One")
    @rails = technologies(:rails)
    @rails.update_columns(github_stars: 57_123, github_description: "Ruby on Rails", github_archived: false,
      github_pushed_at: Time.utc(2026, 12, 1), github_license: "MIT", github_language: "Ruby", github_fetched_at: Time.utc(2026, 12, 5, 4))
    @homegrown = Technology.create!(name: "Homegrown", description: "Ours.")
    TechnologyLink.create!(from: @homegrown, to: @rails, kind: "based_on")
    post = author.posts.create!(title: "How we deploy", body: "b", summary: "One box.", technologies: [ @rails, @homegrown ], topics: [ topics(:web_dev) ])
    assert post.publish
  end

  test "a guest opens a technology with a repository from the list" do
    visit technologies_path
    click_link "GitHub stars"
    assert_selector ".technology-sort a[aria-current]", text: "GitHub stars"
    assert_equal "rails", first("#technologies h3 a").text
    take_screenshot

    click_link "rails", exact: true

    assert_selector "h1", text: "rails"
    assert_selector ".technology-description", text: "from GitHub, as of December 5, 2026"
    assert_selector ".github-facts", text: /Stars\s+57,123/
    assert_selector ".technology-links li", text: "Homegrown is based on rails"
    assert_selector ".technology-topics a", text: "Web dev"
    assert_selector ".post-list h3 a", text: "How we deploy"
    take_screenshot
  end

  test "the sort marks the active sort and reorders the rows" do
    names = -> { all("#technologies h3 a").map(&:text) }
    visit technologies_path
    assert_selector ".technology-sort a[aria-current]", text: "Name"
    by_name = names.call
    assert_equal by_name.sort_by(&:downcase), by_name

    click_link "GitHub stars"
    assert_selector ".technology-sort a[aria-current]", text: "GitHub stars"
    assert_equal 1, all(".technology-sort a[aria-current]").size
    assert_equal "rails", names.call.first

    click_link "Posts"
    assert_selector ".technology-sort a[aria-current]", text: "Posts"
    assert_equal [ "Homegrown", "rails" ], names.call.first(2).sort_by(&:downcase)
    assert_equal by_name.size, names.call.size
  end

  test "a draft's new technology shows to its author and not to a visitor" do
    drafted = Technology.create!(name: "Quuxdb")
    users(:one).posts.create!(title: "Draft", body: "b", technologies: [ drafted ])

    visit technology_path(drafted)
    assert_no_selector "h1", text: "Quuxdb"

    mock_github(uid: users(:one).identities.find_by!(provider: "github").uid, username: users(:one).username)
    visit root_path
    within("nav") { click_button "Sign in with GitHub" }
    assert_button "Sign out"

    visit technology_path(drafted)
    assert_selector "h1", text: "Quuxdb"
    assert_selector ".badge", text: "unreviewed"
    assert_selector "meta[name='robots'][content='noindex']", visible: false
    take_screenshot
  end

  test "a technology without a repository has no GitHub block" do
    visit technology_path(@homegrown)

    assert_selector "h1", text: "Homegrown"
    assert_selector ".badge", text: "unreviewed"
    assert_selector ".post-list h3 a", text: "How we deploy"
    assert_no_selector ".github-facts"
    assert_no_text "star"
    take_screenshot
  end
end
