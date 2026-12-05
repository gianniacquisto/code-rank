require "application_system_test_case"

# The / menu and the list keys on the post body are script on a plain textarea, and
# what typing, Tab and Undo do there is the browser's, so they need a real one.
class PostEditorSystemTest < ApplicationSystemTestCase
  setup do
    mock_github(uid: "1001", username: "user-one", avatar_url: "/icon.png")
    visit new_session_path
    within("main") { click_button "Sign in with GitHub" }
    click_link "Write a post"
    fill_in "Title", with: "Why we moved to Postgres"
    find_field("Body").click
  end

  test "an author writes a post with the menu and the list keys, and the post page shows it" do
    type "## Why", :enter, "- cost", :enter, "- hosting", :tab, :enter
    type "/mer"
    assert_selector "[role=option]", count: 1, text: "Mermaid diagram"
    take_screenshot
    type :enter
    assert_no_selector "[role=listbox]"
    # The diagram's sample is selected, so typing replaces it.
    type "flowchart LR", :enter, "  web --> db"
    type :down, :right, :right, :right, :enter
    type "/ima"
    record_file_chooser
    type :enter
    assert evaluate_script("window.fileChooserOpened"), "expected the Image entry to open the file input"
    assert_field "Body", with: "## Why\n- cost\n  - hosting\n```mermaid\nflowchart LR\n  web --> db\n```\n"

    attach_file "Add an image", Rails.public_path.join("icon.png").to_s
    assert_selector "[role=status]", text: "Image added to the body."
    body = "## Why\n- cost\n  - hosting\n```mermaid\nflowchart LR\n  web --> db\n```\n![icon](#{Upload.last.url})\n"
    assert_field "Body", with: body

    click_button "Save draft"

    assert_selector ".post-status", text: "Draft"
    assert_equal body, Post.last.body.gsub("\r\n", "\n")
    assert_selector ".post-body h2", text: "Why"
    assert_selector ".post-body li li", text: "hosting"
    assert_selector ".post-body pre.mermaid svg"
    assert_selector ".post-body img"
    assert_empty policy_violations
    take_screenshot
  end

  test "the menu opens only for a slash at the start of a line outside code" do
    type "a /"
    assert_no_selector "[role=listbox]"
    type :enter, "```", :enter, "/"
    assert_no_selector "[role=listbox]"
    type :enter, "```", :enter, "  /"
    assert_selector "[role=listbox] [role=option]", count: 11

    type :escape
    assert_no_selector "[role=listbox]"
    assert_field "Body", with: "a /\n```\n/\n```\n  /"
  end

  test "typing filters, the arrows and a click pick, and Undo brings the typed text back" do
    type "/head"
    assert_selector "[role=option]", count: 2
    assert_selector "[role=option][aria-selected=true]", text: "Heading 2"
    type :down
    assert_selector "[role=option][aria-selected=true]", text: "Heading 3"
    assert_equal find("[role=option][aria-selected=true]")[:id], find_field("Body")["aria-activedescendant"]
    type :tab
    assert_field "Body", with: "### "
    assert_equal "post_body", evaluate_script("document.activeElement.id")

    undo
    assert_field "Body", with: "/head"

    # Undo leaves what it restored selected.
    type :right, :enter, "text", :enter, "/"
    find("[role=option]", text: "Divider").click
    # A rule straight under text would make that text a heading.
    assert_field "Body", with: "/head\ntext\n\n---\n"

    type "- a", :enter, "  /quo", :enter, "said"
    assert_field "Body", with: "/head\ntext\n\n---\n- a\n  > said"
  end

  test "every entry's markdown renders as what it is named" do
    {
      "Heading 2" => "h2", "Heading 3" => "h3", "Bulleted list" => "ul li", "Numbered list" => "ol li",
      "Quote" => "blockquote", "Code block" => "pre code", "Table" => "table td", "Divider" => "hr",
      "Link" => "a[href]:not(.anchor)", "Mermaid diagram" => "pre.mermaid"
    }.each do |entry, element|
      fill_in "Body", with: ""
      type "Text", :enter, "/#{entry}", :enter
      # Typed over what is selected, or after the marker.
      type "x" unless entry.in?([ "Divider", "Mermaid diagram" ])

      html = Nokogiri::HTML5.fragment(PostMarkdown.new(find_field("Body").value).to_html)
      assert html.at_css(element), "#{entry} did not render as #{element}: #{html}"
      # A link is part of the paragraph it is typed in.
      assert_includes html.css("p").map(&:text), "Text", "#{entry} changed the line above it" unless entry == "Link"
    end
  end

  test "Tab indents list lines only, and Escape then Tab leaves" do
    type "1. one", :enter, "2. two", :tab
    assert_field "Body", with: "1. one\n   2. two"
    type [ :shift, :tab ]
    assert_field "Body", with: "1. one\n2. two"
    assert_equal "post_body", evaluate_script("document.activeElement.id")
    assert_match "Escape, then Tab", find_field("Body")["aria-description"]

    type :escape, :tab
    assert_equal "image_upload", evaluate_script("document.activeElement.id")
    assert_field "Body", with: "1. one\n2. two"

    # A list marker in code is not a list.
    fill_in "Body", with: "```\n- flag"
    find_field("Body").click
    type :tab
    assert_equal "image_upload", evaluate_script("document.activeElement.id")
    assert_field "Body", with: "```\n- flag"

    # A selection over several lines moves its list lines together.
    fill_in "Body", with: "- a\n- b\ntext\n- c"
    find_field("Body").click
    execute_script "document.getElementById('post_body').setSelectionRange(4, 14)"
    type :tab
    assert_field "Body", with: "- a\n  - b\ntext\n  - c"

    fill_in "Body", with: ""
    find_field("Body").click
    type "plain", :tab
    assert_equal "image_upload", evaluate_script("document.activeElement.id")
    assert_field "Body", with: "plain"
  end

  test "a pick never takes text that was there before the slash" do
    # The text after the slash, how far the cursor goes into it, and what is typed there.
    [ [ "The plan", 1 ], [ "Code", 4 ], [ "a list of costs", 1 ] ].each do |line, steps|
      body_with_cursor_at_start line
      type "/"
      assert_selector "[role=listbox]"
      type(*[ :right ] * steps)
      assert_no_selector "[role=listbox]"
      type :enter
      assert_equal "/#{line}".insert(steps + 1, "\n"), find_field("Body").value
    end

    # The key right after the cursor moved, before the page has heard of the move.
    body_with_cursor_at_start "Code"
    type "/"
    execute_script <<~JS
      const body = document.getElementById("post_body")
      body.setSelectionRange(5, 5)
      body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true, cancelable: true }))
    JS
    assert_field "Body", with: "/Code"

    # What is typed after the slash is replaced, and the text behind it stays.
    body_with_cursor_at_start "The plan"
    type "/quox", :backspace, :enter
    assert_field "Body", with: "> The plan"

    # Taking out text that was there ends the menu too.
    body_with_cursor_at_start "The plan"
    type "/", :delete
    assert_no_selector "[role=listbox]"
    assert_field "Body", with: "/he plan"
  end

  test "a line or paragraph separator in the body does not stop the menu or Tab" do
    execute_script <<~JS
      const body = document.getElementById("post_body")
      body.value = "one\\u2028two\\u2029three\\n- a\\n- b"
      body.setSelectionRange(body.value.length, body.value.length)
    JS
    type :tab
    assert_equal "one two three\n- a\n  - b", find_field("Body").value
    type :enter, "/quo"
    assert_selector "[role=option]", count: 1, text: "Quote"
  end

  test "Undo after Tab puts the cursor back, so typing does not replace the line" do
    type "- a", :enter, "- b", :tab, :tab
    assert_field "Body", with: "- a\n    - b"
    undo
    undo
    assert_field "Body", with: "- a\n- b"
    type "c"
    assert_field "Body", with: "- a\n- bc"
  end

  test "an author links a technology from the [[ menu, previews it and saves" do
    postgres = Technology.create!(name: "PostgreSQL", reviewed: true)
    type "We store it in [[postg"
    assert_selector "[role=listbox] [role=option]", count: 1, text: "PostgreSQL"
    assert_selector "[role=option]", text: "technology"
    take_screenshot
    type :enter
    assert_no_selector "[role=listbox]"
    type "."
    assert_field "Body", with: "We store it in [[technology:PostgreSQL]]."

    preview = window_opened_by { click_button "Preview" }
    preview_html = within_window(preview) do
      assert_text "Preview, not saved. Close this tab to keep editing."
      assert_selector ".post-body a.wikilink:not([rel])", text: "PostgreSQL"
      assert_empty policy_violations
      find(".post-body")["innerHTML"]
    end
    preview.close
    assert_equal 0, Post.count

    click_button "Save draft"
    assert_selector ".post-status", text: "Draft"
    assert_equal preview_html, find(".post-body")["innerHTML"]
    click_link "Publish"
    check "I agree to publish my posts under CC BY 4.0"
    click_button "Publish"
    assert_text "Published."
    take_screenshot

    within(".post-body") { click_link "PostgreSQL" }
    assert_current_path technology_path(postgres)
    assert_link "Why we moved to Postgres"
  end

  test "the [[ menu lists topics too, and a pick replaces only what was typed after it opened" do
    type "[[Web"
    assert_selector "[role=option]", count: 1, text: "Web dev"
    find("[role=option]", text: "Web dev").click
    assert_field "Body", with: "[[topic:Web dev]]"
    undo
    assert_field "Body", with: "[[Web"

    body_with_cursor_at_start "The plan"
    type "[[rai"
    assert_selector "[role=option]", count: 1, text: "rails"
    type :tab
    assert_field "Body", with: "[[technology:rails]]The plan"

    # The closing brackets already there are not doubled.
    body_with_cursor_at_start "]] after"
    type "[[rai"
    assert_selector "[role=option]", text: "rails"
    type :enter, "!"
    assert_field "Body", with: "[[technology:rails]]! after"

    # Moving past text that was there ends the menu.
    body_with_cursor_at_start "rails"
    type "[["
    assert_selector "[role=listbox]"
    type :right
    assert_no_selector "[role=listbox]"
    type :enter
    assert_equal "[[r\nails", find_field("Body").value

    fill_in "Body", with: ""
    find_field("Body").click
    type "```", :enter, "[[rai"
    assert_no_selector "[role=listbox]"
  end

  test "an author creates a technology from the [[ menu when no technology matches" do
    type "Running on [[Postgres 17"
    assert_selector "[role=listbox] [role=option]", count: 1, text: 'Create "Postgres 17" (unreviewed)'
    take_screenshot
    type :enter, "."
    assert_field "Body", with: "Running on [[technology:Postgres 17]]."
    assert_selector "input[name='post[new_technologies][]'][value='Postgres 17']", visible: :hidden

    # A name that is already there is offered as it is, and a typed prefix of another kind is not a name.
    type " [[rai"
    assert_selector "[role=option]", text: "rails"
    assert_no_selector "[role=option]", text: "Create"
    type :escape, " [[topic:Nope"
    assert_no_selector "[role=listbox]"

    click_button "Save draft"

    assert_selector ".post-status", text: "Draft"
    assert_not Technology.find_by!(name: "Postgres 17").reviewed?
    assert_selector ".post-body a.wikilink", text: "Postgres 17"
    take_screenshot

    visit technologies_path
    assert_selector "h1", text: "Technologies"
    assert_no_text "Postgres 17"
  end

  test "keys are left to an input method while it composes" do
    type "/quo"
    assert_selector "[role=option]", count: 1
    assert evaluate_script(<<~JS), "expected the composing Enter not to be taken"
      document.getElementById("post_body").dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", isComposing: true, bubbles: true, cancelable: true }))
    JS
    assert_field "Body", with: "/quo"
  end

  test "an image goes to the cursor after focus moved away" do
    type "before", :enter, :enter, "after", :up
    # What a click on the file input does before its chooser opens.
    execute_script "document.getElementById('image_upload').focus()"
    attach_file "Add an image", Rails.public_path.join("icon.png").to_s
    assert_selector "[role=status]", text: "Image added to the body."
    assert_field "Body", with: "before\n![icon](#{Upload.last.url})\n\nafter"

    # It went in as typing does, so Undo takes it out again.
    find_field("Body").click
    undo
    assert_field "Body", with: "before\n\nafter"
  end

  test "an image does not take the focus from a field being typed in" do
    type "before", :enter
    find_field("Title").click
    attach_file "Add an image", Rails.public_path.join("icon.png").to_s
    assert_selector "[role=status]", text: "Image added to the body."
    assert_field "Body", with: "before\n![icon](#{Upload.last.url})\n"
    assert_equal "post_title", evaluate_script("document.activeElement.id")
  end

  private
    # To whatever has the focus, with the cursor where it is.
    def type(*keys)
      keys.inject(page.driver.browser.action) do |actions, key|
        next actions.key_down(key.first).send_keys(key.last).key_up(key.first) if key.is_a?(Array)

        actions.send_keys(key)
      end.perform
    end

    def body_with_cursor_at_start(text)
      fill_in "Body", with: text
      find_field("Body").click
      execute_script "document.getElementById('post_body').setSelectionRange(0, 0)"
    end

    # The browser's own Undo. The key chord for it differs by platform.
    def undo
      execute_script "document.execCommand('undo')"
    end

    # A headless browser shows no file chooser, so the click that opens one is noted instead.
    def record_file_chooser
      execute_script "document.getElementById('image_upload').addEventListener('click', () => window.fileChooserOpened = true)"
    end

    # Buffered, so it also reports what was blocked before it started observing.
    def policy_violations
      evaluate_script(<<~JS)
        (() => {
          const observer = new ReportingObserver(() => {}, { types: ["csp-violation"], buffered: true })
          observer.observe()
          return observer.takeRecords().map(report => `${report.body.effectiveDirective} ${report.body.blockedURL}`)
        })()
      JS
    end
end
