require "test_helper"

class TopicsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @author = users(:one)
    @author.update!(created_at: 1.year.ago, name: "User One")
  end

  test "a guest reads a root: its description, children and the posts of both, newest first and once each" do
    older = travel_to(Time.utc(2026, 3, 1)) { create_post("Older", topics: [ topics(:ai) ], summary: "In short.") }
    both = travel_to(Time.utc(2026, 3, 2)) { create_post("Both", topics: [ topics(:ai), topics(:llms) ]) }
    child = travel_to(Time.utc(2026, 3, 3)) { create_post("Child", topics: [ topics(:llms) ]) }
    create_post("Elsewhere", topics: [ topics(:data) ])

    get topic_path(topics(:ai))

    assert_response :success
    assert_select "title", "AI - Code Rank"
    assert_select "h1", "AI"
    assert_select ".topic-description", "Building with machine learning models."
    assert_select ".topic-children a[href=?]", "/topics/llms", "LLMs"
    assert_equal [ child, both, older ].map { |post| post_path(post) }, css_select(".post-list h3 a").map { |link| link["href"] }
    assert_select ".post-list li:last-child", /In short\./
    assert_select ".post-list li:last-child", /User One/
    assert_select ".post-list li:last-child time[datetime='2026-03-01T00:00:00Z']", "March 1, 2026"
  end

  test "a child lists only its own posts, and links to its root" do
    create_post("Root only", topics: [ topics(:ai) ])
    create_post("Mine", topics: [ topics(:llms) ])

    get topic_path(topics(:llms))

    assert_response :success
    assert_equal [ "Mine" ], css_select(".post-list h3 a").map(&:text)
    assert_select ".topic-parent a[href=?]", "/topics/ai", "AI"
    assert_select ".topic-children", false
  end

  test "drafts, removed posts and a suspended author's posts count for neither list" do
    technologies = [ technologies(:rails) ]
    create_post("Draft", publish: false, topics: [ topics(:ai) ], technologies: technologies)
    create_post("Gone", topics: [ topics(:ai) ], technologies: technologies).removed!
    suspended = users(:two)
    suspended.update!(created_at: 1.year.ago)
    create_post("Hidden", author: suspended, topics: [ topics(:llms) ], technologies: technologies)
    suspended.update!(suspended_at: Time.current)

    get topic_path(topics(:ai))

    assert_response :success
    assert_select ".post-list", false
    assert_select ".topic-technologies", false
    assert_select "p", "No posts yet."
  end

  test "technologies are the ten most linked from the listed posts, ties by name" do
    popular = Technology.create!(name: "zeta", github_repo: "z/zeta")
    others = (1..9).map { |number| Technology.create!(name: "tool-#{number}") }
    create_post("One", topics: [ topics(:ai) ], technologies: [ popular, *others, technologies(:rails) ])
    create_post("Two", topics: [ topics(:llms) ], technologies: [ popular ])
    create_post("Elsewhere", topics: [ topics(:data) ], technologies: [ technologies(:django) ])

    get topic_path(topics(:ai))

    # Eleven are linked: zeta twice, then rails and the nine tools once each, of which tool-9 sorts last.
    assert_equal [ "zeta", "rails", *(1..8).map { |number| "tool-#{number}" } ], css_select(".topic-technologies li").map { |item| item.text.strip }
    assert_select ".topic-technologies a[href='/technologies/zeta']", "zeta"
  end

  test "the index lists every topic for a guest, children indented under their root, with post counts" do
    create_post("Root and child", topics: [ topics(:ai), topics(:llms) ])
    create_post("Child", topics: [ topics(:llms) ])
    create_post("Root", topics: [ topics(:ai) ])
    create_post("Draft", publish: false, topics: [ topics(:data) ])

    get topics_path

    assert_response :success
    assert_select "title", "Topics - Code Rank"
    assert_select "h1", "Topics"
    assert_equal [ "AI 3 posts", "LLMs 2 posts", "Data 0 posts", "Web dev 0 posts" ], css_select(".topic-list li").map { |item| item.text.squish }
    assert_equal [ "LLMs 2 posts" ], css_select(".topic-list li.topic-child").map { |item| item.text.squish }
    assert_select ".topic-list a[href=?]", "/topics/llms", "LLMs"
  end

  test "an unknown topic is a 404" do
    get "/topics/nothing-here"

    assert_response :not_found
  end

  private
    def create_post(title, author: @author, publish: true, **attributes)
      author.posts.create!(title: title, body: "b", **attributes).tap { |post| assert post.publish if publish }
    end
end
