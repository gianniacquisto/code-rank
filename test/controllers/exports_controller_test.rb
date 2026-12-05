require "test_helper"

class ExportsControllerTest < ActionDispatch::IntegrationTest
  include AdminTestHelpers

  setup do
    @author = users(:one)
    @author.update!(created_at: 1.year.ago, name: "Ada")
    @post = publish(@author, "Why SQLite", technologies: [ technologies(:rails) ], topics: [ topics(:web_dev) ])
  end

  test "a signed-out visitor downloads the documented shape" do
    get "/export.json"

    assert_response :success
    assert_equal "application/json", response.media_type
    assert_equal 'attachment; filename="code-rank-export.json"', response.headers["Content-Disposition"]
    assert_equal %w[schema_version authors posts technologies topics], export.keys
    assert_equal 1, export["schema_version"]
    assert_equal [ {
      "id" => @author.id, "name" => "Ada",
      "accounts" => [ { "provider" => "github", "id" => "1001", "login" => "user-one", "url" => "https://github.com/user-one" } ]
    } ], export["authors"]

    post = export["posts"].sole
    assert_equal %w[slug url title summary body author_id license license_url attribution technologies topics published_at created_at updated_at], post.keys
    assert_equal "why-sqlite", post["slug"]
    assert_equal "http://www.example.com/posts/why-sqlite", post["url"]
    assert_equal "# Because", post["body"]
    assert_equal @author.id, post["author_id"]
    assert_equal "CC-BY-4.0", post["license"]
    assert_equal "https://creativecommons.org/licenses/by/4.0/", post["license_url"]
    assert_equal '"Why SQLite" by Ada, http://www.example.com/posts/why-sqlite, licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)', post["attribution"]
    assert_equal [ "rails" ], post["technologies"]
    assert_equal [ "web-dev" ], post["topics"]
  end

  test "a post with an upload link exports its body unchanged" do
    body = "Before.\n\n![diagram](/uploads/2026/0123456789abcdef0123456789abcdef.png)\n\nAfter."
    @post.update!(body: body)

    get "/export.json"

    assert_equal body, export["posts"].sole["body"]
  end

  test "technologies carry sources with the fetched facts, and outbound links" do
    technologies(:rails).update_columns(github_stars: 57_000, github_etag: "secret-etag", github_fetched_at: Time.utc(2026, 12, 5, 4))
    homegrown = Technology.create!(name: "Homegrown", description: "Ours.")
    TechnologyLink.create!(from: homegrown, to: technologies(:rails), kind: "based_on")

    get "/export.json"

    rails = technology("rails")
    assert_equal %w[slug url name reviewed description homepage_url sources links created_at updated_at], rails.keys
    assert_equal "http://www.example.com/technologies/rails", rails["url"]
    assert_equal [ {
      "kind" => "github", "id" => "rails/rails", "url" => "https://github.com/rails/rails",
      "stars" => 57_000, "description" => nil, "archived" => nil, "pushed_at" => nil, "license" => nil, "language" => nil,
      "fetched_at" => "2026-12-05T04:00:00.000000Z"
    } ], rails["sources"]
    assert_equal [], rails["links"], "only outbound links"
    assert_not_includes response.body, "secret-etag"

    ours = technology("homegrown")
    assert_equal false, ours["reviewed"]
    assert_equal [], ours["sources"]
    assert_equal [ { "kind" => "based_on", "to" => "rails" } ], ours["links"]
  end

  test "every topic is listed with its parent, roots before children" do
    get "/export.json"

    assert_equal Topic.count, export["topics"].size
    llms = export["topics"].find { |topic| topic["slug"] == "llms" }
    assert_equal %w[slug url name description reviewed parent created_at updated_at], llms.keys
    assert_equal "ai", llms["parent"]
    slugs = export["topics"].pluck("slug")
    assert_operator slugs.index("ai"), :<, slugs.index("llms")
  end

  test "drafts, removed posts and suspended authors stay out, as does personal data" do
    admin = create_admin
    @author.update!(avatar_url: "https://avatars.example.com/private")
    @author.accept_license!("CC-BY-4.0")
    @author.sessions.create!(ip_address: "203.0.113.9", user_agent: "SecretAgent")
    @author.posts.create!(title: "Unfinished", body: "draft words")
    publish(@author, "Taken down").remove(by: admin, reason: "spam reason")
    suspended = users(:two)
    suspended.update!(created_at: 1.year.ago)
    publish(suspended, "Hidden")
    suspended.suspend(by: admin, reason: "abuse reason")

    get "/export.json"

    assert_equal [ "why-sqlite" ], export["posts"].pluck("slug")
    assert_equal [ @author.id ], export["authors"].pluck("id"), "only authors of a publicly visible post"
    [ "@example.com", "avatars.example.com", "203.0.113.9", "SecretAgent", "draft words", "Unfinished",
      "Taken down", "Hidden", "user-two", "the-admin", "reason", "accepted_license", "suspended", "role" ].each do |private_text|
      assert_not_includes response.body, private_text
    end
  end

  test "an author with two GitHub accounts is listed with the one used last, never both" do
    verified = [ { "email" => "one@example.com", "primary" => true, "verified" => true } ]

    travel 1.second
    mock_github(uid: "2002", username: "ada-second", emails: verified)
    sign_in_with_github
    get "/export.json"

    assert_equal [ { "provider" => "github", "id" => "2002", "login" => "ada-second", "url" => "https://github.com/ada-second" } ],
      export["authors"].sole["accounts"]
    assert_not_includes response.body, "1001"
    etag = response.headers["ETag"]

    travel 1.second
    mock_github(uid: "1001", username: "user-one")
    sign_in_with_github
    get "/export.json", headers: { "If-None-Match" => etag }

    assert_response :success
    assert_equal [ { "provider" => "github", "id" => "1001", "login" => "user-one", "url" => "https://github.com/user-one" } ],
      export["authors"].sole["accounts"]
    assert_not_includes response.body, "ada-second"
  end

  test "is privately cached, revalidated each time and answered with 304 when unchanged" do
    get "/export.json"
    assert_equal "no-cache, private", response.headers["Cache-Control"]
    etag = response.headers["ETag"]
    assert etag.present?

    get "/export.json", headers: { "If-None-Match" => etag }

    assert_response :not_modified
    assert_equal "no-cache, private", response.headers["Cache-Control"]
  end

  test "an author signing in again does not change the ETag" do
    mock_github(uid: "1001", username: "user-one", name: "Ada")
    sign_in_with_github

    assert_sign_in_leaves_the_export_unchanged
  end

  test "signing in again with the account used last does not change the ETag" do
    mock_github(uid: "2002", username: "ada-second", name: "Ada",
      emails: [ { email: "one@example.com", primary: true, verified: true } ])
    travel 1.second
    sign_in_with_github

    assert_sign_in_leaves_the_export_unchanged
  end

  test "a new avatar, which the export does not show, does not change the ETag" do
    mock_github(uid: "1001", username: "user-one", name: "Ada")
    sign_in_with_github
    mock_github(uid: "1001", username: "user-one", name: "Ada", avatar_url: "https://avatars.example.com/new")

    assert_sign_in_leaves_the_export_unchanged
    assert_equal "https://avatars.example.com/new", @author.reload.avatar_url
  end

  test "a new login or name given at sign-in changes the ETag" do
    mock_github(uid: "1001", username: "user-one", name: "Ada")
    sign_in_with_github

    [ { username: "ada-renamed", name: "Ada" }, { username: "ada-renamed", name: "Grace" } ].each do |info|
      get "/export.json"
      etag = response.headers["ETag"]
      travel 1.second
      mock_github(uid: "1001", **info)
      sign_in_with_github
      get "/export.json", headers: { "If-None-Match" => etag }

      assert_response :success, info.inspect
    end
  end

  test "the ETag changes with whatever the export shows" do
    admin = create_admin
    rails = technologies(:rails)
    link = nil
    changes = {
      "post edit" => -> { @post.update!(body: "edited") },
      "post topics" => -> { @post.topics = [ topics(:data) ] },
      "post technologies" => -> { @post.technologies = [] },
      "author name" => -> { @author.update!(name: "Grace") },
      "author account" => -> { @author.identities.sole.touch },
      "technology" => -> { rails.update!(description: "d") },
      "unchanged repository fetched again" => -> { rails.update_columns(github_fetched_at: Time.current) },
      "link added" => -> { link = TechnologyLink.create!(from: rails, to: technologies(:django), kind: "extends") },
      "link removed" => -> { link.destroy! },
      "topic" => -> { topics(:data).update!(description: "d") },
      "post removed" => -> { @post.remove(by: admin, reason: "r") }
    }
    get "/export.json"

    changes.each do |name, change|
      before = response.headers["ETag"]
      travel 1.second
      change.call
      get "/export.json", headers: { "If-None-Match" => before }
      assert_response :success, name
    end
  end

  test "allows 30 requests an hour from one address" do
    counting_rate_limits do
      30.times { get "/export.json" }
      assert_response :success

      get "/export.json"
      assert_response :too_many_requests

      get "/export.json", env: { "REMOTE_ADDR" => "198.51.100.7" }
      assert_response :success

      travel 61.minutes
      get "/export.json"
      assert_response :success
    end
  end

  private
    def export
      response.parsed_body
    end

    # Signs in as mock_github last said, later than everything so far.
    def assert_sign_in_leaves_the_export_unchanged
      get "/export.json"
      document, etag = response.body, response.headers["ETag"]

      travel 1.minute
      assert_difference("Session.count", 1) { sign_in_with_github }
      get "/export.json"
      assert_equal document, response.body
      get "/export.json", headers: { "If-None-Match" => etag }

      assert_response :not_modified
    end

    def technology(slug)
      export["technologies"].find { |technology| technology["slug"] == slug }
    end

    def publish(author, title, **attributes)
      author.posts.create!(title: title, body: "# Because", **attributes).tap { |post| assert post.publish }
    end

    # The test environment's cache stores nothing, so the limit's counter gets a real one for the block.
    def counting_rate_limits
      memory = ActiveSupport::Cache::MemoryStore.new
      store = ExportsController.cache_store
      store.define_singleton_method(:increment) { |*args, **options| memory.increment(*args, **options) }
      yield
    ensure
      store.singleton_class.remove_method(:increment)
    end
end
