require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
  setup do
    @author = users(:one)
    @author.update!(created_at: 1.year.ago, name: "User One")
  end

  test "a guest reads what Code Rank is and the ten latest posts, newest first, with a link to all" do
    posts = (1..11).map do |day|
      travel_to(Time.utc(2026, 3, day)) { create_post("Post #{day}", summary: "Summary #{day}.", technologies: [ technologies(:rails), technologies(:django) ]) }
    end
    create_post("Draft", publish: false)

    get root_path

    assert_response :success
    assert_select "h1", "Architecture decisions, written down by the people who made them."
    assert_equal posts.reverse.first(10).map { |post| post_path(post) }, css_select(".post-list h3 a").map { |link| link["href"] }
    assert_select ".post-list > li:first-child", /User One/
    assert_select ".post-list > li:first-child", /Summary 11\./
    assert_equal %w[ django rails ], css_select(".post-list > li:first-child .post-technologies a").map(&:text)
    assert_select ".post-list > li:first-child a[href=?]", technology_path(technologies(:rails)), "rails"
    assert_select "main a[href=?]", posts_path, "more --all"
  end

  test "topics are a tree by name with the public posts of each and its children, zero included" do
    create_post("Root and child", topics: [ topics(:ai), topics(:llms) ])
    create_post("Child", topics: [ topics(:llms) ])
    create_post("Draft", publish: false, topics: [ topics(:data) ])

    get root_path

    assert_equal [ "AI 2 posts", "LLMs 2 posts", "Data 0 posts", "Web dev 0 posts" ], css_select(".topic-row").map { |item| item.text.squish }
    assert_select ".topic-list > li > ul .topic-row a[href=?]", topic_path(topics(:llms)), "LLMs"
    assert_select ".topic-list a[href=?]", topic_path(topics(:ai)), "AI"
    assert_select "#connect-your-agent h2", "Connect your agent"
    assert_select "main a[href=?]", topics_path, "all topics"
  end

  test "without posts it says so" do
    get root_path

    assert_select "p", "No posts yet."
  end

  test "the nav links the brand, posts, topics and technologies, and offers a guest sign-in" do
    get root_path

    assert_equal [ [ "/", "Code Rank" ], [ "/posts", "./Posts" ], [ "/topics", "./Topics" ], [ "/technologies", "./Technologies" ], [ "/#connect-your-agent", "./MCP" ] ],
      css_select("nav a").map { |link| [ link["href"], link["aria-label"] || link.text.strip ] }
    assert_select "nav button", "Sign in with GitHub"
  end

  test "says how to connect an agent to the MCP server of the host asked" do
    get root_path

    assert_select "h2", "Connect your agent"
    assert_select "p code", "http://www.example.com/mcp"
    assert_select "pre code", "claude mcp add --transport http code-rank http://www.example.com/mcp"
    cursor = css_select("pre code").last.text
    assert_equal({ "mcpServers" => { "code-rank" => { "url" => "http://www.example.com/mcp" } } }, JSON.parse(cursor))
  end

  private
    def create_post(title, publish: true, **attributes)
      @author.posts.create!(title: title, body: "b", **attributes).tap { |post| assert post.publish if publish }
    end
end
