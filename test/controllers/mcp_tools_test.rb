require "test_helper"

# What each tool of POST /mcp answers, see docs/mcp.md.
class McpToolsTest < ActionDispatch::IntegrationTest
  include AdminTestHelpers

  setup do
    @author = users(:one)
    @author.update!(created_at: 1.year.ago, name: "Ada")
    @post = publish("Why SQLite", summary: "One file.", body: "We were deploying a **ledger** to one box.",
      technologies: [ technologies(:rails), technologies(:django) ], topics: [ topics(:web_dev), topics(:ai) ])
  end

  test "search_posts finds a post and answers its metadata without the body" do
    answer = call_tool("search_posts", query: "ledger")

    assert_equal [ {
      "title" => "Why SQLite", "slug" => "why-sqlite", "url" => "http://www.example.com/posts/why-sqlite", "summary" => "One file.",
      "author" => { "name" => "Ada", "url" => "https://github.com/user-one" },
      "technologies" => [ { "slug" => "django", "name" => "django" }, { "slug" => "rails", "name" => "rails" } ],
      "topics" => [ { "slug" => "ai", "name" => "AI" }, { "slug" => "web-dev", "name" => "Web dev" } ],
      "published_at" => @post.published_at.utc.iso8601(6)
    } ], answer["posts"]
    assert_equal false, response.parsed_body.dig("result", "isError")
    assert_equal answer, JSON.parse(response.parsed_body.dig("result", "content", 0, "text"))
  end

  test "search_posts matches every word, in the title, summary or body, by its stem" do
    assert_equal [ "why-sqlite" ], found(query: "sqlite file deploy")
    assert_equal [], found(query: "sqlite postgres")
  end

  test "search_posts reads FTS5 syntax as plain words" do
    [ 'ledger"', "ledger -", "ledger AND", "(ledger", "ledger*", "ledger\u0000" ].each do |query|
      call_tool("search_posts", query: query)

      assert_response :success, query.inspect
      assert_equal false, response.parsed_body.dig("result", "isError"), query.inspect
    end
    assert_equal [], found(query: "title:ledger")
    assert_equal [], found(query: "ledger OR sqlite")
    assert_equal [], found(query: "!!!")
  end

  test "search_posts refuses an empty or overlong query and a limit out of range" do
    [ {}, { query: "" }, { query: "  " }, { query: "a" * 201 }, { query: 5 }, { query: "a", limit: 0 }, { query: "a", limit: 26 },
      { query: "a", limit: "5" }, { query: "a", limit: 2.5 }, { query: "a", topic: "" } ].each do |arguments|
      call_tool("search_posts", **arguments)

      assert_equal(-32602, response.parsed_body.dig("error", "code"), arguments.inspect)
    end
    assert_equal [], found(query: "a" * 200)
    assert_equal [ "why-sqlite" ], found(query: "ledger", limit: nil, topic: nil)
  end

  test "search_posts answers 10 posts unless told otherwise, 25 at most" do
    26.times { |number| publish("Kettle #{number}") }

    assert_equal 10, found(query: "kettle").size
    assert_equal 3, found(query: "kettle", limit: 3).size
    assert_equal 25, found(query: "kettle", limit: 25).size
  end

  test "search_posts puts the better match first, then the newer" do
    weak = publish("Notes", body: "heron " + "filler " * 200)
    older = travel_to(2.days.ago) { publish("Heron one", body: "heron heron") }
    newer = publish("Heron two", body: "heron heron")

    assert_equal [ newer.slug, older.slug, weak.slug ], found(query: "heron")
  end

  test "search_posts narrows to a topic with its children, and to a technology, by slug or name" do
    child = publish("Ledger in a model", body: "ledger", topics: [ topics(:llms) ])
    other = publish("Ledger alone", body: "ledger")

    assert_equal [ child.slug, @post.slug ].sort, found(query: "ledger", topic: "ai").sort
    assert_equal [ child.slug ], found(query: "ledger", topic: "LLMs")
    assert_equal [ @post.slug ], found(query: "ledger", topic: "Web dev", technology: "Rails")
    assert_equal [], found(query: "ledger", technology: "react")
    assert_includes found(query: "ledger"), other.slug
  end

  test "search_posts says when it knows no such topic or technology" do
    assert_tool_error "Topic not found.", "search_posts", query: "ledger", topic: "nothing"
    assert_tool_error "Technology not found.", "search_posts", query: "ledger", technology: "nothing"
  end

  test "search_posts follows edits and leaves out drafts, removed posts and suspended authors" do
    admin = create_admin
    @author.posts.create!(title: "Unfinished ledger", body: "ledger")
    publish("Removed ledger", body: "ledger").remove(by: admin, reason: "r")
    suspended = users(:two)
    suspended.update!(created_at: 1.year.ago)
    publish("Suspended ledger", body: "ledger", author: suspended)
    suspended.suspend(by: admin, reason: "r")

    assert_equal [ "why-sqlite" ], found(query: "ledger")

    @post.update!(body: "Now about an almanac.")
    assert_equal [], found(query: "ledger")
    assert_equal [ "why-sqlite" ], found(query: "almanac")

    suspended.unsuspend(by: admin)
    assert_equal 1, found(query: "ledger").size
  end

  test "get_post answers the markdown body with the license and the attribution line" do
    answer = call_tool("get_post", slug: "why-sqlite")

    assert_equal %w[title slug url summary author technologies topics published_at body_markdown license attribution updated_at], answer.keys
    assert_equal "We were deploying a **ledger** to one box.", answer["body_markdown"]
    assert_equal "http://www.example.com/posts/why-sqlite", answer["url"]
    assert_equal({ "id" => "CC-BY-4.0", "name" => "CC BY 4.0", "url" => "https://creativecommons.org/licenses/by/4.0/" }, answer["license"])
    assert_equal '"Why SQLite" by Ada, http://www.example.com/posts/why-sqlite, licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)', answer["attribution"]
    assert_equal @post.updated_at.utc.iso8601(6), answer["updated_at"]
  end

  test "get_post says the same of an unknown post and of one hidden from the public" do
    admin = create_admin
    @author.posts.create!(title: "Unfinished", body: "b")
    publish("Removed").remove(by: admin, reason: "r")
    suspended = users(:two)
    suspended.update!(created_at: 1.year.ago)
    publish("Suspended", author: suspended)
    suspended.suspend(by: admin, reason: "r")

    %w[ nothing unfinished removed suspended Why\ SQLite ].each do |slug|
      assert_tool_error "Post not found.", "get_post", slug: slug
    end
  end

  test "list_topics answers the tree, a root counting each public post of its children once" do
    publish("Both", topics: [ topics(:ai), topics(:llms) ])
    publish("Child only", topics: [ topics(:llms) ])
    @author.posts.create!(title: "Draft", body: "b", topics: [ topics(:data) ])

    tree = call_tool("list_topics")["topics"]

    assert_equal [ [ "ai", 3 ], [ "data", 0 ], [ "web-dev", 1 ] ], tree.map { |topic| topic.values_at("slug", "post_count") }
    assert_equal({ "slug" => "ai", "name" => "AI", "url" => "http://www.example.com/topics/ai",
      "description" => "Building with machine learning models.", "post_count" => 3,
      "children" => [ { "slug" => "llms", "name" => "LLMs", "url" => "http://www.example.com/topics/llms", "description" => nil, "post_count" => 2 } ] }, tree.first)
    assert_equal [], tree.second["children"]
  end

  test "get_technology answers its sources as a list, its links and its posts" do
    rails = technologies(:rails)
    rails.update_columns(github_stars: 57_000, github_etag: "secret-etag", github_fetched_at: Time.utc(2026, 12, 5, 4),
      description: "A web framework.", homepage_url: "https://rubyonrails.org")
    TechnologyLink.create!(from: rails, to: technologies(:django), kind: "based_on")

    answer = call_tool("get_technology", name: "rails")

    assert_equal %w[slug url name reviewed description homepage_url sources links post_count posts], answer.keys
    assert_equal [ "rails", "http://www.example.com/technologies/rails", "A web framework.", "https://rubyonrails.org" ],
      answer.values_at("slug", "url", "description", "homepage_url")
    assert_equal [ {
      "kind" => "github", "id" => "rails/rails", "url" => "https://github.com/rails/rails",
      "stars" => 57_000, "description" => nil, "archived" => nil, "pushed_at" => nil, "license" => nil, "language" => nil,
      "fetched_at" => "2026-12-05T04:00:00.000000Z"
    } ], answer["sources"]
    assert_equal [ { "kind" => "based_on", "to" => "django" } ], answer["links"]
    assert_equal 1, answer["post_count"]
    assert_equal call_tool("search_posts", query: "ledger")["posts"], call_tool("get_technology", name: "rails")["posts"]
    assert_not_includes response.body, "secret-etag"
  end

  test "get_technology takes a name too, and has no sources for one that is not on GitHub" do
    Technology.create!(name: "Event Sourcing DB", reviewed: true)

    answer = call_tool("get_technology", name: "Event Sourcing DB")

    assert_equal [ "event-sourcing-db", [], [], 0, [] ], answer.values_at("slug", "sources", "links", "post_count", "posts")
    assert_tool_error "Technology not found.", "get_technology", name: "nothing"
  end

  test "get_technology lists the 25 newest public posts and counts them all" do
    26.times { |number| travel_to(number.minutes.ago) { publish("Number #{number}", technologies: [ technologies(:react) ]) } }
    @author.posts.create!(title: "Draft", body: "b", technologies: [ technologies(:react) ])

    answer = call_tool("get_technology", name: "react")

    assert_equal 26, answer["post_count"]
    assert_equal (0..24).map { |number| "number-#{number}" }, answer["posts"].pluck("slug")
  end

  private
    def publish(title, body: "words", author: @author, **attributes)
      author.posts.create!(title: title, body: body, **attributes).tap { |post| assert post.publish }
    end

    # The structured output, or nil when the call was refused.
    def call_tool(name, **arguments)
      post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: name, arguments: arguments } }.to_json,
        headers: { "Content-Type" => "application/json" }
      response.parsed_body.dig("result", "structuredContent")
    end

    def found(**arguments)
      call_tool("search_posts", **arguments).fetch("posts").pluck("slug")
    end

    def assert_tool_error(message, name, **arguments)
      call_tool(name, **arguments)

      assert_response :success
      assert_equal({ "content" => [ { "type" => "text", "text" => message } ], "isError" => true }, response.parsed_body["result"])
    end
end
