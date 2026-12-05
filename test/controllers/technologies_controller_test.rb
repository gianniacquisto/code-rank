require "test_helper"

class TechnologiesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @rails = technologies(:rails)
    @author = users(:one)
    @author.update!(created_at: 1.year.ago, name: "User One")
  end

  test "a guest reads a technology with the facts fetched from GitHub" do
    @rails.update_columns(description: "A web framework.", homepage_url: "https://rubyonrails.org", github_description: "Ruby on Rails",
      github_stars: 57_123, github_archived: false, github_pushed_at: Time.utc(2026, 12, 1), github_license: "MIT",
      github_language: "Ruby", github_fetched_at: Time.utc(2026, 12, 5, 4))

    get technology_path(@rails)

    assert_response :success
    assert_equal "/technologies/rails", technology_path(@rails)
    assert_select "title", "rails - Code Rank"
    assert_select "h1", "rails"
    assert_select ".technology-description", "A web framework."
    assert_select ".technology-homepage a[href='https://rubyonrails.org'][rel='nofollow ugc']"
    assert_select ".github-facts a[href='https://github.com/rails/rails'][rel='nofollow ugc']", "rails/rails"
    assert_select ".github-facts", /57,123 stars/
    assert_select ".github-facts", /from GitHub, as of December 5, 2026/
    assert_select ".github-facts", /Last active December 1, 2026/
    assert_select ".github-facts", /License: MIT/
    assert_select ".github-facts", /Language: Ruby/
    assert_select ".badge", false
    assert_not_includes response.body, "Ruby on Rails"
  end

  test "a stored address with markup in it stays an escaped https link" do
    @rails.update_columns(homepage_url: %(https://example.com/?a=1&b="><script>), github_description: nil)

    get technology_path(@rails)

    assert_select ".technology-homepage a[href=?]", %(https://example.com/?a=1&b="><script>), %(https://example.com/?a=1&b="><script>)
    assert_select ".technology-homepage script", false
    assert_includes response.body, %(href="https://example.com/?a=1&amp;b=&quot;&gt;&lt;script&gt;")

    @rails.update_columns(homepage_url: "javascript:alert(1)")
    get technology_path(@rails)
    assert_select ".technology-homepage a[href=?]", "https://javascript:alert(1)"
  end

  test "without a description of its own it shows GitHub's, labelled and dated" do
    @rails.update_columns(github_description: "Ruby on <Rails>", github_stars: 1, github_fetched_at: Time.utc(2026, 12, 5))

    get technology_path(@rails)

    assert_select ".technology-description", /Ruby on <Rails>/
    assert_select ".technology-description", /from GitHub, as of December 5, 2026/
    assert_select ".github-facts", /1 star\b/
  end

  test "badges what is unreviewed and what is archived" do
    @rails.update_columns(reviewed: false, github_archived: true, github_stars: 2, github_fetched_at: Time.current)
    create_post("Public")

    get technology_path(@rails)

    assert_select ".badge", "unreviewed"
    assert_select ".badge", "archived on GitHub"
  end

  test "before the first fetch it links the repository and counts nothing" do
    get technology_path(@rails)

    assert_select ".github-facts a[href='https://github.com/rails/rails']"
    assert_not_includes css_select(".github-facts").text, "star"
    assert_not_includes css_select(".github-facts").text, "as of"
  end

  test "without a repository there is no GitHub block and no star count" do
    homegrown = Technology.create!(name: "Homegrown", reviewed: true)

    get technology_path(homegrown)

    assert_response :success
    assert_select ".github-facts", false
    assert_not_includes css_select("main").text, "star"
    assert_select "p", "No posts yet."
  end

  test "lists the publicly visible posts that link it, newest first, and their topics" do
    older = travel_to(Time.utc(2026, 3, 1)) { create_post("Older", topics: [ topics(:llms) ]) }
    newer = travel_to(Time.utc(2026, 3, 2)) { create_post("Newer", topics: [ topics(:llms) ]) }
    create_post("Elsewhere", technologies: [ technologies(:django) ], topics: [ topics(:data) ])
    create_post("Draft", publish: false, topics: [ topics(:web_dev) ])
    create_post("Gone", topics: [ topics(:web_dev) ]).removed!
    suspended = users(:two)
    suspended.update!(created_at: 1.year.ago)
    create_post("Hidden", author: suspended, topics: [ topics(:web_dev) ])
    suspended.update!(suspended_at: Time.current)

    get technology_path(@rails)

    assert_equal [ newer, older ].map { |post| post_path(post) }, css_select(".post-list h3 a").map { |link| link["href"] }
    assert_select ".post-list li:last-child time[datetime='2026-03-01T00:00:00Z']", "March 1, 2026"
    assert_equal [ "LLMs" ], css_select(".technology-topics a").map(&:text)
    assert_select ".technology-topics a[href='/topics/llms']"
  end

  test "shows its links to and from other technologies" do
    TechnologyLink.create!(from: @rails, to: technologies(:django), kind: "based_on")
    TechnologyLink.create!(from: technologies(:react), to: @rails, kind: "extends")

    get technology_path(@rails)

    assert_equal [ "rails is based on django", "react extends rails" ], css_select(".technology-links li").map { |item| item.text.squish }
    assert_select ".technology-links a[href='/technologies/django']", "django"
    assert_select ".technology-links a[href='/technologies/react']", "react"
    assert_select ".technology-links a[href='/technologies/rails']", false
  end

  test "an unknown technology is a 404" do
    get "/technologies/nothing-here"
    assert_response :not_found

    get "/technologies/technology-#{@rails.id}"
    assert_response :not_found, "a technology with a slug has no second address"
  end

  test "a row left without a slug is listed and read by its id" do
    Technology.insert!({ name: "Late", reviewed: true })
    late = Technology.find_by!(name: "Late")

    get technologies_path
    assert_select "a[href='/technologies/technology-#{late.id}']", "Late"

    get "/technologies/technology-#{late.id}"
    assert_select "h1", "Late"
  end

  test "the list is by name, with each technology's stars and posts" do
    @rails.update_columns(github_stars: 57_123, github_fetched_at: Time.utc(2026, 12, 5))
    technologies(:react).update_columns(reviewed: false)
    create_post("One")
    create_post("Two", technologies: [ technologies(:react) ])

    get technologies_path

    assert_response :success
    assert_equal %w[ django rails react ], listed
    assert_select "#technologies li:nth-child(2)", /57,123 stars on GitHub, as of December 5, 2026/
    assert_select "#technologies li:nth-child(2)", /1 post\b/
    assert_select "#technologies li:first-child", /0 posts/
    assert_not_includes css_select("#technologies li:first-child").text, "star"
    assert_select "#technologies li:last-child .badge", "unreviewed"
    assert_select "#technologies li .badge", 1
  end

  test "the list leaves out an unreviewed technology until a publicly visible post links it" do
    drafted = Technology.create!(name: "Drafted")
    post = create_post("Draft", publish: false, technologies: [ drafted ])

    get technologies_path
    assert_equal %w[ django rails react ], listed

    assert post.publish
    get technologies_path
    assert_equal %w[ django Drafted rails react ], listed

    @author.update!(suspended_at: Time.current)
    get technologies_path
    assert_equal %w[ django rails react ], listed
  end

  test "the list sorts by GitHub stars, those without any last" do
    @rails.update_columns(github_stars: 0, github_fetched_at: Time.current)
    technologies(:react).update_columns(github_stars: 200, github_fetched_at: Time.current)

    get technologies_path(sort: "stars")

    assert_equal %w[ react rails django ], listed
    assert_select ".technology-sort a[aria-current='true']", "GitHub stars"
  end

  test "the list sorts by the number of publicly visible posts" do
    create_post("One", technologies: [ technologies(:react) ])
    create_post("Two", technologies: [ technologies(:react), @rails ])
    3.times { |number| create_post("Draft #{number}", publish: false, technologies: [ technologies(:django) ]) }

    get technologies_path(sort: "posts")

    assert_equal %w[ react rails django ], listed
  end

  test "an unknown sort is by name" do
    get technologies_path(sort: "nonsense")

    assert_equal %w[ django rails react ], listed
  end

  test "nobody can add or star a technology" do
    login_as @author

    get technologies_path

    assert_select "h1", "Technologies"
    assert_select "title", "Technologies - Code Rank"
    assert_select "a", { text: "Add new technology", count: 0 }
    assert_select "#technologies form", false
  end

  test "every route to a technology has an action" do
    actions = Rails.application.routes.routes.filter_map { |route| route.defaults[:action] if route.defaults[:controller] == "technologies" }

    assert_equal %w[ index show ], actions.sort
    assert_empty actions - TechnologiesController.action_methods.to_a
  end

  private
    def listed
      css_select("#technologies h3 a").map(&:text)
    end

    def create_post(title, author: @author, publish: true, technologies: [ @rails ], **attributes)
      author.posts.create!(title: title, body: "b", technologies: technologies, **attributes).tap { |post| assert post.publish if publish }
    end
end
