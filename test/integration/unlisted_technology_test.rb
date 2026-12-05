require "test_helper"

# An unreviewed technology with no publicly visible post, see docs/technologies.md.
class UnlistedTechnologyTest < ActionDispatch::IntegrationTest
  include AdminTestHelpers

  setup do
    @author = users(:one)
    @other = users(:two)
    [ @author, @other ].each { |user| user.update!(created_at: 1.year.ago) }
    @quux = Technology.create!(name: "Quuxdb")
    @draft = @author.posts.create!(title: "Draft", body: "[[technology:Quuxdb]]", technologies: [ @quux ])
  end

  test "it is not listed, whoever asks" do
    assert_not_includes Technology.listed, @quux
    login_as @author

    get technologies_path

    assert_select "#technologies h3 a", { text: "Quuxdb", count: 0 }
  end

  test "the sitemap and the export leave it out, with the links that point at it" do
    TechnologyLink.create!(from: technologies(:rails), to: @quux, kind: "extends")
    TechnologyLink.create!(from: technologies(:rails), to: technologies(:django), kind: "based_on")

    assert_not_in_sitemap_or_export

    assert_equal [ { "kind" => "based_on", "to" => "django" } ], exported("rails")["links"]
  end

  test "its page is a 404 for a visitor and another user, and not indexed for its author and an admin" do
    get technology_path(@quux)
    assert_response :not_found

    login_as @other
    get technology_path(@quux)
    assert_response :not_found
    logout

    [ @author, create_admin ].each do |user|
      login_as user
      get technology_path(@quux)
      assert_response :success, user.username
      assert_select "meta[name='robots'][content='noindex']"
      logout
    end
  end

  test "a removed post of one's own does not show it" do
    @draft.removed!
    login_as @author

    get technology_path(@quux)

    assert_response :not_found
  end

  test "related-technology lines hide an end the viewer may not see" do
    TechnologyLink.create!(from: technologies(:rails), to: @quux, kind: "extends")

    get technology_path(technologies(:rails))
    assert_select ".technology-links", false
    assert_not_includes response.body, "Quuxdb"
    assert_select "meta[name='robots']", false

    login_as @author
    get technology_path(technologies(:rails))
    assert_select ".technology-links li", /Quuxdb/
  end

  test "MCP does not find it, nor name it in another technology's links" do
    TechnologyLink.create!(from: technologies(:rails), to: @quux, kind: "extends")

    [ "quuxdb", "Quuxdb" ].each do |name|
      result = mcp("get_technology", name: name)
      assert result["isError"], name
      assert_equal "Technology not found.", result.dig("content", 0, "text")
    end
    assert mcp("search_posts", query: "x", technology: "quuxdb")["isError"]
    assert_equal [], mcp("get_technology", name: "rails").dig("structuredContent", "links")
  end

  test "the [[ menu and the form list offer it to its author and an admin only" do
    [ [ @author, true ], [ create_admin, true ], [ @other, false ] ].each do |user, offered|
      login_as user

      get link_targets_path(q: "quux")
      assert_equal offered ? [ "Quuxdb" ] : [], response.parsed_body.pluck("name"), user.username
      get new_post_path
      assert_select "select#post_technology_ids option", { text: "Quuxdb", count: offered ? 1 : 0 }, user.username
      logout
    end
  end

  test "Create with the name in another case joins the one there is, and saving keeps it" do
    login_as @other

    assert_no_difference "Technology.count" do
      post posts_path, params: { post: { title: "Mine", body: "[[technology:QUUXDB]]", new_technologies: [ "QUUXDB" ] } }
    end
    mine = @other.posts.sole
    assert_equal [ @quux ], mine.technologies.to_a

    get edit_post_path(mine)
    assert_select "select#post_technology_ids option[selected]", "Quuxdb"
  end

  test "the form keeps offering what the post has joined" do
    @draft.removed!
    login_as @author
    @draft.draft!
    get edit_post_path(@draft)
    assert_select "select#post_technology_ids option[selected]", "Quuxdb"

    patch post_path(@draft), params: { post: { title: "Draft", technology_ids: [ @quux.id ] } }
    assert_equal [ @quux ], @draft.reload.technologies.to_a
  end

  test "a preview shows no name for a guessed id, only what the body links by name" do
    login_as @other

    post preview_posts_path, params: { post: { title: "Probe", body: "b", technology_ids: [ *1..500, @quux.id, technologies(:rails).id ] } }

    assert_response :success
    assert_includes response.body, technology_path(technologies(:rails))
    assert_not_includes response.body, "Quuxdb"
    assert_not_includes response.body, technology_path(@quux)

    post preview_posts_path, params: { post: { title: "Named", body: "[[technology:Quuxdb]]" } }
    assert_includes response.body, technology_path(@quux)
  end

  test "a rejected save shows no name for a guessed id" do
    login_as @other
    mine = @other.posts.create!(title: "Mine")

    post posts_path, params: { post: { title: "", technology_ids: [ @quux.id ] } }
    assert_response :unprocessable_entity
    assert_select "select#post_technology_ids option", { text: "Quuxdb", count: 0 }

    patch post_path(mine), params: { post: { title: "", technology_ids: [ @quux.id ] } }
    assert_response :unprocessable_entity
    assert_select "select#post_technology_ids option", { text: "Quuxdb", count: 0 }
    assert_empty mine.reload.technologies
  end

  test "a save does not join a guessed id, and keeps the rest of what was picked" do
    login_as @other
    picked = [ @quux.id, technologies(:rails).id ]

    post posts_path, params: { post: { title: "Mine", technology_ids: picked } }
    mine = @other.posts.sole
    assert_equal [ technologies(:rails) ], mine.technologies.to_a

    patch post_path(mine), params: { post: { title: "Mine", technology_ids: picked } }
    assert_redirected_to post_path(mine)
    assert_equal [ technologies(:rails) ], mine.reload.technologies.to_a

    get technology_path(@quux)
    assert_response :not_found
  end

  test "once a post that links it is published it appears everywhere" do
    assert @draft.publish

    assert_appears_everywhere
  end

  test "once reviewed it appears everywhere" do
    @quux.update!(reviewed: true)

    assert_appears_everywhere
  end

  private
    def assert_not_in_sitemap_or_export
      get "/sitemap/sitemap.xml"
      assert_not_includes response.body, technology_url(@quux)
      get "/export.json"
      assert_nil exported("quuxdb")
    end

    def assert_appears_everywhere
      get "/sitemap/sitemap.xml"
      assert_includes response.body, technology_url(@quux)
      get "/export.json"
      assert exported("quuxdb")
      get technologies_path
      assert_select "#technologies h3 a", "Quuxdb"
      get technology_path(@quux)
      assert_response :success
      assert_not mcp("get_technology", name: "Quuxdb")["isError"]

      login_as @other
      get link_targets_path(q: "quux")
      assert_equal [ "Quuxdb" ], response.parsed_body.pluck("name")
      get new_post_path
      assert_select "select#post_technology_ids option", "Quuxdb"
    end

    def exported(slug)
      response.parsed_body["technologies"].find { |technology| technology["slug"] == slug }
    end

    def mcp(tool, **arguments)
      post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: tool, arguments: arguments } }.to_json,
        headers: { "Content-Type" => "application/json" }
      response.parsed_body.fetch("result")
    end
end
