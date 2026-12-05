require "test_helper"

class PostsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @author = users(:one)
    @author.update!(created_at: 1.year.ago, username: "user-one", name: "User One", avatar_url: "https://avatars.githubusercontent.com/u/1001?v=4")
    @other = users(:two)
    @admin = User.create!(role: "admin", username: "the-admin")
    @admin.identities.create!(provider: "github", uid: "9000")
  end

  test "a signed-in user writes a draft, with technologies picked from the existing ones" do
    login_as @author
    get new_post_path
    assert_select "form[action=?][data-turbo=false]", posts_path do
      assert_select "select[multiple][name='post[technology_ids][]'] option", text: "rails"
    end

    assert_difference "Post.count", 1 do
      post posts_path, params: { post: { title: "Our queue", summary: "Short.", body: "Prose.", technology_ids: [ "", technologies(:rails).id ] } }
    end

    created = Post.find_by!(slug: "our-queue")
    assert_equal [ @author, "draft", [ technologies(:rails) ] ], [ created.author, created.status, created.technologies.to_a ]
    assert_redirected_to post_path(created)
  end

  test "saving joins what the body links as well as what was picked" do
    login_as @author

    post posts_path, params: { post: { title: "Linked", body: "[[technology:rails]] [[topic:LLMs]]", technology_ids: [ "", technologies(:django).id ], topic_ids: [ "", topics(:data).id ] } }

    assert_redirected_to post_path("linked")
    created = Post.sole
    assert_equal [ technologies(:django), technologies(:rails) ].sort_by(&:id), created.technologies.order(:id).to_a
    assert_equal [ topics(:data), topics(:llms) ].sort_by(&:id), created.topics.order(:id).to_a

    # Taking the link out keeps the join until the author unchecks it.
    patch post_path("linked"), params: { post: { body: "none", technology_ids: [ "", technologies(:rails).id ], topic_ids: [ "", topics(:llms).id ] } }
    assert_equal [ [ technologies(:rails) ], [ topics(:llms) ] ], [ created.reload.technologies.to_a, created.topics.to_a ]

    patch post_path("linked"), params: { post: { body: "[[technology:react]]" } }
    assert_equal [ technologies(:rails), technologies(:react) ].sort_by(&:id), created.reload.technologies.order(:id).to_a

    patch post_path("linked"), params: { post: { title: "", body: "[[technology:django]]" } }
    assert_response :unprocessable_entity
    assert_not_includes created.reload.technologies, technologies(:django)
  end

  test "a technology chosen in the menu is created unreviewed on save and joined" do
    login_as @author
    body = "Running on [[technology:Postgres 17]], again [[technology:postgres 17]]."

    assert_difference "Technology.count", 1 do
      post posts_path, params: { post: { title: "New", body: body, new_technologies: [ "Postgres 17" ] } }
    end

    created = Technology.find_by!(name: "Postgres 17")
    assert_not created.reviewed?
    assert_equal [ created ], Post.sole.technologies.to_a

    get technologies_path
    assert_select "#technologies h3 a", { text: "Postgres 17", count: 0 }, "a draft's technology is not listed"

    assert_no_difference "Technology.count" do
      patch post_path("new"), params: { post: { body: body, new_technologies: [ "Postgres 17" ] } }
    end
  end

  test "a link deleted before saving, and a link only typed, create nothing" do
    login_as @author

    assert_no_difference "Technology.count" do
      post posts_path, params: { post: { title: "Gone", body: "Nothing, `[[technology:Coded]]`.", new_technologies: [ "Deleted", "Coded" ] } }
      post posts_path, params: { post: { title: "Typed", body: "[[technology:Typed]] [[topic:Chosen]]", new_technologies: [ "Chosen" ] } }
    end
    assert_equal 2, Post.count
  end

  test "one save creates three technologies at most, of 60 characters at most" do
    login_as @author
    long = "x" * 61
    names = [ long, "y" * 60, "two", "three", "four" ]

    assert_difference "Technology.count", 3 do
      post posts_path, params: { post: { title: "Many", body: names.map { "[[technology:#{_1}]]" }.join(" "), new_technologies: names } }
    end
    assert_equal [ "y" * 60, "two", "three" ], Technology.order(:id).last(3).map(&:name)
  end

  test "a chosen name another technology has in another case links the existing one" do
    login_as @author

    assert_no_difference "Technology.count" do
      post posts_path, params: { post: { title: "Case", body: "[[technology:RAILS]]", new_technologies: [ "RAILS" ] } }
    end
    assert_equal [ technologies(:rails) ], Post.sole.technologies.to_a
  end

  test "a post that does not save creates nothing, and the form keeps the choice" do
    login_as @author

    assert_no_difference "Technology.count" do
      post posts_path, params: { post: { title: "", body: "[[technology:Kept]]", new_technologies: [ "Kept" ] } }
    end
    assert_response :unprocessable_entity
    assert_select "input[type=hidden][name='post[new_technologies][]'][value=?]", "Kept"
  end

  test "a preview creates nothing" do
    login_as @author

    assert_no_difference "Technology.count" do
      post preview_posts_path, params: { post: { body: "[[technology:Later]]", new_technologies: [ "Later" ] } }
    end
    assert_response :success
  end

  test "a preview shows the post page for what was typed and saves nothing" do
    login_as @author
    get new_post_path
    assert_select "button[formaction=?][formtarget=_blank][formnovalidate]", preview_posts_path, "Preview"

    body = "See [[technology:rails]].\n"
    assert_no_difference [ "Post.count", "PostTechnology.count", "PostTopic.count" ] do
      post preview_posts_path, params: { post: { title: "", body: body, technology_ids: [ "", technologies(:django).id ], topic_ids: [ "" ] } }
    end
    assert_response :success
    assert_select ".post-status", "Preview, not saved. Close this tab to keep editing."
    assert_select ".post-body a.wikilink[href=?]:not([rel])", technology_path(technologies(:rails))
    assert_select ".post-technologies a", 2
    assert_select ".post-actions", 0
    assert_select "meta[property='og:url']", 0
    assert_no_match "unsafe-inline", response.headers["Content-Security-Policy"]
  end

  test "a preview from the edit form, which sends PATCH, changes nothing of the post" do
    published = create_post(published: true)
    login_as @author

    assert_no_changes -> { [ published.reload.title, published.body, published.technology_ids ] } do
      patch preview_posts_path, params: { post: { title: "Changed", body: "```mermaid\ngraph TD\n```", technology_ids: [ technologies(:rails).id ] } }
    end
    assert_response :success
    assert_select "h1", "Changed"
    assert_select "pre.mermaid"
    assert_match "style-src 'self' 'unsafe-inline'", response.headers["Content-Security-Policy"]
  end

  test "the post form's token is good for saving and for the preview" do
    published = create_post(published: true)
    login_as @author
    ActionController::Base.allow_forgery_protection = true

    get edit_post_path(published)
    token = css_select("form.post-form input[name=authenticity_token]").first["value"]

    patch preview_posts_path, params: { authenticity_token: token, post: { title: "t", body: "b" } }
    assert_response :success
    patch post_path(published), params: { authenticity_token: token, post: { body: "saved" } }
    assert_redirected_to post_path(published)
    post preview_posts_path, params: { post: { title: "t", body: "b" } }
    assert_response :unprocessable_entity
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test "a preview is for the signed in, and refuses more than a post may hold" do
    post preview_posts_path, params: { post: { body: "b" } }
    assert_redirected_to new_session_path

    login_as @author
    post preview_posts_path, params: { post: { title: "t", body: "x" * 100_001 } }
    assert_response :unprocessable_entity
    assert_match "Body is too long", response.body
  end

  test "a post titled Preview does not take the preview's address" do
    login_as @author

    post posts_path, params: { post: { title: "Preview", body: "b" } }

    assert_redirected_to post_path("preview-2")
  end

  test "a technology repeated in the request is added once" do
    login_as @author
    id = technologies(:rails).id

    post posts_path, params: { post: { title: "Twice", body: "b", technology_ids: [ id, id, "0#{id}" ] } }

    assert_redirected_to post_path("twice")
    assert_equal [ technologies(:rails) ], Post.sole.technologies.to_a

    patch post_path("twice"), params: { post: { technology_ids: [ technologies(:django).id, technologies(:django).id ] } }

    assert_redirected_to post_path("twice")
    assert_equal [ technologies(:django) ], Post.sole.technologies.to_a
  end

  test "an author attaches existing topics, replaces them and clears them" do
    login_as @author
    get new_post_path
    assert_select ".topic-choices input[type=checkbox][name='post[topic_ids][]'][value=?]", topics(:llms).id.to_s
    assert_select ".topic-choices label.topic-child", "LLMs"

    id = topics(:llms).id
    post posts_path, params: { post: { title: "Tagged", body: "b", topic_ids: [ "", id, id, "0#{id}" ] } }

    assert_redirected_to post_path("tagged")
    assert_equal [ topics(:llms) ], Post.sole.topics.to_a

    get edit_post_path("tagged")
    assert_select ".topic-choices input[checked][value=?]", id.to_s

    patch post_path("tagged"), params: { post: { title: "", topic_ids: [ "", topics(:data).id ] } }
    assert_response :unprocessable_entity
    assert_equal [ topics(:llms) ], Post.sole.topics.to_a

    patch post_path("tagged"), params: { post: { topic_ids: [ "" ] } }
    assert_redirected_to post_path("tagged")
    assert_empty Post.sole.topics
  end

  test "a post cannot create a topic or take one that does not exist" do
    login_as @author

    assert_no_difference [ "Topic.count", "Post.count" ] do
      post posts_path, params: { post: { title: "New topic", body: "b", topic_ids: [ "0" ], topics_attributes: [ { name: "Mine" } ] } }
    end
    assert_response :not_found
  end

  test "a post page lists its topics, each linking to the topic's page" do
    published = create_post(published: true, topics: [ topics(:llms), topics(:data) ])

    get post_path(published)

    assert_equal [ "Data", "LLMs" ], css_select(".post-topics a").map(&:text)
    assert_select ".post-topics a[href='/topics/llms']", "LLMs"
  end

  test "author, status, slug, license and first publish are not taken from the form" do
    login_as @author

    post posts_path, params: { post: { title: "Mine", body: "b", author_id: @other.id, status: "published", slug: "chosen", license: "none", published_at: "2020-01-01" } }

    created = Post.sole
    assert_equal [ @author.id, "draft", "mine", "CC-BY-4.0", nil ], [ created.author_id, created.status, created.slug, created.license, created.published_at ]
  end

  test "writing needs a signed-in user" do
    existing = create_post

    get new_post_path
    assert_redirected_to new_session_path
    get edit_post_path(existing)
    assert_redirected_to new_session_path

    assert_no_difference("Post.count") { post posts_path, params: { post: { title: "x" } } }
    assert_redirected_to new_session_path
    patch post_path(existing), params: { post: { title: "taken over" } }
    assert_redirected_to new_session_path
    assert_equal "A title", existing.reload.title
  end

  test "a form that does not validate comes back, and leaves the technologies as they were" do
    existing = create_post(technologies: [ technologies(:rails) ])
    login_as @author

    patch post_path(existing), params: { post: { title: "", technology_ids: [ "", technologies(:django).id ] } }

    assert_response :unprocessable_entity
    assert_select ".error-messages li", "Title can't be blank"
    assert_select "form[action=?]", post_path(existing)
    assert_equal [ technologies(:rails) ], existing.reload.technologies.to_a

    assert_no_difference("Post.count") { post posts_path, params: { post: { title: "", body: "b" } } }
    assert_response :unprocessable_entity
  end

  test "the author and an admin edit; another user cannot" do
    existing = create_post(published: true)

    login_as @other
    get edit_post_path(existing)
    assert_response :forbidden
    patch post_path(existing), params: { post: { title: "taken over" } }
    assert_response :forbidden
    assert_equal "A title", existing.reload.title

    [ @author, @admin ].each do |editor|
      login_as editor
      get edit_post_path(existing)
      assert_response :success
      patch post_path(existing), params: { post: { title: "Edited by #{editor.username}" } }
      assert_redirected_to post_path(existing)
      assert_equal [ "Edited by #{editor.username}", @author.id ], [ existing.reload.title, existing.author_id ]
    end
  end

  test "a draft is a 404 for guests and other users, and shown to its author and an admin" do
    draft = create_post

    assert_not_visible draft
    login_as @other
    assert_not_visible draft

    [ @author, @admin ].each do |reader|
      login_as reader
      get post_path(draft)
      assert_response :success
      assert_select ".post-status", /Draft/
    end
  end

  test "a removed post is a 404 for everyone but admins, and its author cannot edit it" do
    removed = create_post(published: true).tap(&:removed!)

    assert_not_visible removed
    [ @other, @author ].each do |user|
      login_as user
      assert_not_visible removed
      get edit_post_path(removed)
      assert_response :not_found
      patch post_path(removed), params: { post: { title: "back" } }
      assert_response :not_found
    end
    assert_equal "A title", removed.reload.title

    login_as @admin
    get post_path(removed)
    assert_response :success
    assert_select ".post-status", /Removed/
    get edit_post_path(removed)
    assert_response :success
  end

  test "an unknown slug is a 404" do
    get "/posts/nothing-here"

    assert_response :not_found
  end

  test "a guest reads a published post with its author, technologies, date and license" do
    published = travel_to(Time.utc(2026, 3, 4)) do
      create_post(published: true, summary: "In short.", technologies: [ technologies(:rails) ],
        body: "## Numbers\n\n[docs](https://example.com/docs)")
    end

    get post_path(published)

    assert_response :success
    assert_select "title", "A title - Code Rank"
    assert_select "article h1", "A title"
    assert_select ".post-summary", "In short."
    assert_select ".post-body h2#h-numbers a.anchor[href='#h-numbers']"
    assert_select ".post-body a[href='https://example.com/docs'][rel='nofollow ugc']", "docs"
    assert_select ".post-author img[src=?]", @author.avatar_url
    assert_select ".post-author a[href='https://github.com/user-one'][rel='nofollow ugc']", "User One"
    assert_select ".post-technologies a[href='/technologies/rails']", "rails"
    assert_select "time[datetime='2026-03-04T00:00:00Z']", "March 4, 2026"
    assert_select ".post-license a[rel~=license][href='https://creativecommons.org/licenses/by/4.0/']", "CC BY 4.0"
    assert_select "article a:not(.anchor):not([rel~=license]):not([href^='/'])" do |links|
      assert_equal [ "nofollow ugc" ], links.map { |link| link["rel"] }.uniq
    end
    assert_select "a[href=?]", edit_post_path(published), false
  end

  test "an author without a login or avatar, and a technology without a repository, still render" do
    @author.update!(username: nil, name: nil, avatar_url: nil)
    published = create_post(published: true, technologies: [ Technology.create!(name: "homegrown") ])

    get post_path(published)

    assert_response :success
    assert_select ".post-author img", false
    assert_select ".post-technologies a[href='/technologies/homegrown']", "homegrown"
  end

  test "mermaid is loaded only on a post that has a diagram, as a full page load with inline styles allowed" do
    published = create_post(published: true, body: "```mermaid\ngraph TD; A-->B\n```\n")

    get post_path(published)

    assert_response :success
    assert_select "pre.mermaid", /graph TD/
    assert_select "script[src*='/assets/mermaid-12.4.1.min'][defer][nonce]"
    assert_select "script[src*='/assets/post_diagrams'][defer][nonce]"
    assert_select "meta[name='turbo-visit-control'][content=reload]"
    assert_select "body[data-turbo=false]"
    policy = response.headers["Content-Security-Policy"]
    assert_includes policy, "style-src 'self' 'unsafe-inline';"
    assert_match(/script-src 'self' 'nonce-[^']+';/, policy)
    assert_no_match(/unsafe-eval/, policy)
    assert_equal 1, policy.scan("unsafe-inline").size
  end

  test "a post without a diagram, and any later page, keep the strict policy and load no mermaid" do
    diagram = create_post(published: true, body: "```mermaid\ngraph TD; A-->B\n```\n")
    plain = create_post(published: true, body: "```ruby\nmermaid\n```\n")
    get post_path(diagram)

    [ post_path(plain), root_path, posts_path ].each do |path|
      get path

      assert_no_match(/mermaid-12|post_diagrams|turbo-visit-control/, response.body)
      assert_select "body[data-turbo]", false
      assert_match(/style-src 'self' 'nonce-/, response.headers["Content-Security-Policy"])
      assert_no_match(/unsafe-inline/, response.headers["Content-Security-Policy"])
    end
  end

  test "the index lists every publicly visible post for a guest, newest first, past the home page's ten" do
    posts = (1..11).map { |day| travel_to(Time.utc(2026, 3, day)) { create_post(published: true, title: "Post #{day}", technologies: [ technologies(:rails) ]) } }
    create_post(title: "Draft")
    create_post(published: true, title: "Gone").removed!

    get posts_path

    assert_response :success
    assert_select "title", "Posts - Code Rank"
    assert_select "h1", "Posts"
    assert_equal posts.reverse.map { |post| post_path(post) }, css_select(".post-list h3 a").map { |link| link["href"] }
    assert_select ".post-list .post-technologies a", "rails"
  end

  test "the nav offers writing to a signed-in user only" do
    get root_path
    assert_select "nav a[href=?]", new_post_path, false

    login_as @author
    get root_path
    assert_select "nav a[href=?]", new_post_path, "Write a post"
  end

  private
    def create_post(published: false, title: "A title", body: "Some prose.", **attributes)
      @author.posts.create!(title: title, body: body, **attributes).tap { |post| assert post.publish if published }
    end

    def assert_not_visible(record)
      get post_path(record)
      assert_response :not_found
      assert_no_match(/Some prose/, response.body) unless Rails.application.config.consider_all_requests_local
    end
end
