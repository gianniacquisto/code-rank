require "application_system_test_case"
require "axe/core"
require "axe/api/run"

# Every page a person can reach, in the states that change what is on it: axe at the
# desktop size and at 375px, no sideways page scroll at 375px, the main flow with the
# keyboard alone, and the border colours of inputs, which axe does not judge.
#
# Each page is first waited for by something only it shows, so a redirect to the
# sign-in page or a page still loading cannot pass.
class AccessibilitySystemTest < ApplicationSystemTestCase
  include UploadFiles
  include AdminTestHelpers

  WCAG_TAGS = %i[ wcag2a wcag2aa wcag21a wcag21aa ].freeze
  BLOCKING = %w[ serious critical ].freeze
  NARROW = 375
  # As long as a title may be, with nowhere to break.
  LONG_TITLE = ("Unbroken" * 25).freeze

  BODY = <<~MARKDOWN.freeze
    ## The pipeline

    We use [[technology:rails]] and a footnote[^1].

    ```mermaid
    flowchart LR
      web[Web app] --> queue[(Solid Queue)]
    ```

    | Database | Reads per second | Writes per second | Backup method | Replication | Licence | Operations burden |
    | --- | --- | --- | --- | --- | --- | --- |
    | PostgreSQL | 120000 | 40000 | continuous_archiving | streaming_replication | PostgreSQL | moderate |

    ```
    #{"bin/rails solid_queue:start --recurring-schedule-file=config/recurring.yml " * 3}
    ```

    - [x] Move the queue
    - [ ] Move the cache

    [^1]: Measured on one machine.
  MARKDOWN

  setup { @violations = [] }

  test "the pages a guest reaches" do
    post = published_post(users(:one), title: "How our queue works")
    long = published_post(users(:two), title: LONG_TITLE)

    visit root_path
    assert_selector "h1", text: "Architecture decisions, written down by the people who made them."
    assert_selector "h2", text: "Connect your agent"
    check_page "home"

    visit posts_path
    assert_selector "h1", text: "Posts"
    assert_link LONG_TITLE
    check_page "posts index, with a long unbroken title"

    visit post_path(post)
    assert_selector "article h1", text: "How our queue works"
    assert_selector "pre.mermaid svg", text: "Solid Queue"
    assert_selector ".post-body img"
    assert_selector ".post-body a.wikilink", text: "rails"
    assert_selector ".post-body h2", text: "The pipeline"
    # The "## " marker is decoration: its alternative text is empty, so a screen reader
    # announces the heading as its text alone.
    marker = evaluate_script("getComputedStyle(document.querySelector('.post-body h2'), '::before').content")
    assert_match %r{\A"## " / ""\z}, marker
    check_page "post"

    visit post_path(long)
    assert_selector "article h1", text: LONG_TITLE
    assert_selector "pre.mermaid svg", text: "Solid Queue"
    check_page "post with a long unbroken title"

    visit topics_path
    assert_selector "h1", text: "Topics"
    check_page "topics index"

    visit topic_path(topics(:llms))
    assert_selector ".topic-parent", text: "Part of AI"
    assert_link "How our queue works"
    check_page "topic"

    visit topic_path(topics(:data))
    assert_selector "h1", text: "Data"
    assert_text "No posts yet."
    within("main") { assert_button "Sign in with GitHub" }
    check_page "topic with no posts"

    visit technologies_path
    assert_selector "h1", text: "Technologies"
    check_page "technology list"

    visit technology_path(technologies(:rails))
    assert_selector "h1", text: "rails"
    assert_link "How our queue works"
    check_page "technology"

    visit license_path
    assert_selector "h1", text: "Licences"
    check_page "licences"

    visit new_session_path
    assert_selector "h1", text: "Sign in"
    check_page "sign in"

    OmniAuth.config.mock_auth[:github] = :invalid_credentials
    within("main") { click_button "Sign in with GitHub" }
    assert_selector ".flash-alert", text: "GitHub sign-in did not complete."
    check_page "alert flash"

    assert_no_violations
  end

  test "the pages a signed-in author reaches" do
    author = sign_in_author
    draft = author.posts.create!(title: "A draft about queues", body: BODY)

    visit new_post_path
    assert_selector "h1", text: "Write a post"
    check_page "new post"

    find_field("Body").click
    find_field("Body").send_keys "/"
    assert_selector "[role=listbox] [role=option]", text: "Heading 2"
    check_page "editor with the / menu open"

    find_field("Body").send_keys :escape, :enter, "[[rai"
    assert_selector "[role=listbox] [role=option]", text: "rails"
    check_page "editor with the [[ menu open"

    find_field("Body").send_keys :escape
    attach_file "Add an image", Rails.root.join("README.md").to_s
    assert_selector "[role=status].error-messages", text: "Only PNG, WebP and SVG images can be uploaded."
    check_page "failed image upload"

    # Spaces pass the browser's "required" and fail on the server.
    fill_in "Title", with: "   "
    click_button "Save draft"
    assert_selector ".error-messages li", text: "Title can't be blank"
    check_page "validation errors"

    visit edit_post_path(draft)
    assert_selector "h1", text: "Edit post"
    check_page "edit post"

    preview = window_opened_by { click_button "Preview" }
    within_window preview do
      assert_selector ".post-status", text: "Preview, not saved."
      assert_selector "pre.mermaid svg", text: "Solid Queue"
      check_page "preview"
    end
    preview.close

    visit post_path(draft)
    assert_selector ".post-status", text: "Draft"
    assert_selector "pre.mermaid svg", text: "Solid Queue"
    check_page "draft post, as its author"

    visit new_post_publication_path(draft)
    assert_field "accept_license"
    check_page "licence agreement step"

    assert_no_violations
  end

  test "the pages an admin reaches" do
    create_admin
    post = published_post(users(:one), title: LONG_TITLE)
    mock_github(uid: "9000", username: "the-admin", avatar_url: "/icon.png")
    sign_in

    visit admin_root_path
    assert_selector "#recent-posts", text: LONG_TITLE
    check_page "admin"

    visit admin_post_removal_path(post)
    assert_button "Remove post"
    check_page "post removal"

    fill_in "Reason for removal", with: "   "
    click_button "Remove post"
    assert_selector ".error-messages"
    check_page "post removal with errors"

    fill_in "Reason for removal", with: "Advertising."
    click_button "Remove post"
    assert_selector ".moderation-history", text: "Advertising."
    check_page "removed post, with its history"

    visit admin_user_suspension_path(users(:two))
    assert_button "Suspend user"
    check_page "user suspension"

    fill_in "Reason for suspension", with: "Spam account."
    click_button "Suspend user"
    assert_selector ".moderation-history", text: "Spam account."
    check_page "suspended user, with the history"

    visit admin_root_path
    assert_selector "#suspended-users", text: "user-two"
    check_page "admin, with a suspended user"

    assert_no_violations
  end

  test "an author writes and publishes a post with the keyboard alone" do
    sign_in_author
    visit root_path

    tab_to "a", "Write a post"
    press :enter
    assert_current_path new_post_path
    assert_selector "h1", text: "Write a post"

    tab_to "#post_title"
    press "Keys only"
    tab_to "#post_body"
    press "Intro", :enter, "- one"
    # On a list line Tab indents, so Escape comes first.
    press :escape
    press :tab
    assert_equal "image_upload", evaluate_script("document.activeElement.id"), "expected focus to leave the editor"

    tab_to "input[type=submit]", "Save draft"
    press :enter
    assert_selector ".post-status", text: "Draft"
    assert_equal "Intro\n- one", Post.last.body.gsub("\r\n", "\n")

    tab_to "a", "Publish"
    press :enter
    assert_field "accept_license"
    tab_to "#accept_license"
    press :space
    tab_to "input[type=submit]", "Publish"
    press :enter
    assert_selector ".flash-notice", text: "Published."
    take_screenshot

    [ [ "./Posts", posts_path, "Posts" ], [ "./Topics", topics_path, "Topics" ],
      [ "./Technologies", technologies_path, "Technologies" ], [ "code-rank_", root_path, "Architecture decisions" ] ].each do |link, path, heading|
      tab_to "nav a", link
      press :enter
      assert_current_path path
      assert_selector "h1", text: heading
    end

    tab_to "nav button", "Sign out"
    press :enter
    assert_selector "nav form[action='/auth/github']"
  end

  test "the header nav's links are read as Posts, Topics and Technologies, without the ./" do
    visit root_path
    names = evaluate_script(<<~JS)
      [...document.querySelectorAll("header .nav-links a")].map(link => {
        const copy = link.cloneNode(true)
        copy.querySelectorAll("[aria-hidden=true]").forEach(node => node.remove())
        return copy.textContent.trim()
      })
    JS
    assert_equal %w[ Posts Topics Technologies MCP ], names
  end

  test "input borders can be told from the page, focused and not" do
    sign_in_author
    visit new_post_path
    assert_selector "h1", text: "Write a post"

    [ "#post_title", "#post_summary", "#post_body", "#image_upload", "#post_technology_ids" ].each do |input|
      assert_computed input, "borderTopColor", "rgb(118, 118, 118)"
    end

    tab_to "#post_title"
    assert_computed "#post_title", "borderTopColor", "rgb(91, 227, 140)"
    assert_computed "#post_title", "outlineStyle", "solid"
    assert_computed "#post_title", "outlineColor", "rgb(91, 227, 140)"
    take_screenshot
  end

  private
    def sign_in
      visit new_session_path
      within("main") { click_button "Sign in with GitHub" }
      # By an attribute only the signed-in page has: reading the text of a button while
      # its page is being left raises, past what Capybara retries.
      assert_selector "nav form[action='#{session_path}']"
    end

    def sign_in_author
      mock_github(uid: "1001", username: "the-author", avatar_url: "/icon.png")
      sign_in
      Identity.find_by!(provider: "github", uid: "1001").user
    end

    # Published, with everything a body can hold and an uploaded image.
    def published_post(author, title:)
      image = Upload.store(user: author, file: uploaded_file(Rails.public_path.join("icon.png").binread))
      post = author.posts.create!(title: title, summary: "One database, one queue.", body: "#{BODY}\n![The icon](#{image.url})\n")
      post.technologies << technologies(:rails)
      post.topics << topics(:llms)
      assert post.publish
      post
    end

    def check_page(name)
      audit name, "desktop"
      narrow do
        assert_equal NARROW, evaluate_script("window.innerWidth"), "expected a #{NARROW}px viewport"
        width, room = evaluate_script("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
        @violations << "#{name}: the page scrolls sideways at #{NARROW}px (#{width}px in #{room}px)" if width > room
        audit name, "#{NARROW}px"
      end
    end

    # Headless Chrome will not make its window this narrow, so the viewport is emulated.
    def narrow
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: NARROW, height: 800, deviceScaleFactor: 1, mobile: false)
      yield
    ensure
      page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    end

    def audit(name, size)
      run = Axe::API::Run.new.according_to(*WCAG_TAGS)
      results = Axe::Core.new(page).call(run).results
      assert_not_empty results.passes, "expected axe to have checked #{name}"

      results.violations.select { |violation| BLOCKING.include?(violation.impact.to_s) }.each do |violation|
        violation.nodes.each do |node|
          @violations << "#{name} (#{size}): #{violation.id} [#{violation.impact}] #{Array(node.target).join(" ")}"
        end
      end
    end

    def assert_no_violations
      assert @violations.empty?, @violations.join("\n")
    end

    def press(*keys)
      keys.each { |key| page.driver.browser.action.send_keys(key).perform }
    end

    # Presses Tab until the focus is on an element matching +selector+, and +text+ if given.
    def tab_to(selector, text = nil)
      200.times do
        press :tab
        return if evaluate_script(<<~JS, selector, text)
          document.activeElement.matches(arguments[0]) &&
            (arguments[1] === null || (document.activeElement.value || document.activeElement.textContent).trim() === arguments[1])
        JS
      end
      flunk "Tab never reached #{selector} #{text}"
    end

    # Waits, since borders change over a transition.
    def assert_computed(selector, property, expected)
      actual = nil
      page.document.synchronize(Capybara.default_max_wait_time, errors: [ Capybara::ExpectationNotMet ]) do
        actual = evaluate_script("getComputedStyle(document.querySelector(arguments[0]))[arguments[1]]", selector, property)
        raise Capybara::ExpectationNotMet unless actual == expected
      end
    rescue Capybara::ExpectationNotMet
      assert_equal expected, actual, "#{property} of #{selector}"
    else
      assert_equal expected, actual
    end
end
