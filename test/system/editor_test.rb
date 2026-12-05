require "application_system_test_case"

# The post form's live editor is script, typed into and drawn under the Content
# Security Policy, so only a real browser shows what it writes.
class EditorSystemTest < ApplicationSystemTestCase
  setup do
    mock_github(uid: "1001", username: "user-one", avatar_url: "/icon.png")
    visit new_session_path
    within("main") { click_button "Sign in with GitHub" }
    assert_selector "nav button", text: "Sign out"
  end

  test "an author writes headings, a nested list, a diagram and an image, and the post shows what was saved" do
    click_link "Write a post"
    fill_in "Title", with: "Why we moved"
    assert_text "Type / for blocks. Tab indents; Escape, then Tab, leaves the editor."
    assert_no_field "post_body"

    editor.click
    type "## Why we moved to Postgres", :enter
    type "We had **three** reasons:", :enter
    type "- cost", :enter, :tab, "hardware", :enter
    type "licences", :enter, :enter
    type "speed", :enter, :enter, :enter

    type "/mer"
    assert_selector "#slash-menu [role=option][aria-selected=true]", text: "Mermaid diagram"
    type :enter
    assert_no_selector "#slash-menu"
    type "flowchart LR", :enter, "  app --> db[(Postgres)]", :down, :end, :enter

    assert_selector ".lp__line--h2", text: "Why we moved to Postgres"
    assert_equal "1", evaluate_script("document.querySelector('.lp__line--list[data-depth=\"1\"]').style.getPropertyValue('--depth')")

    execute_script "document.getElementById('image_upload').addEventListener('click', () => window.imagePickerOpened = true)"
    type "/image"
    assert_selector "#slash-menu [role=option][aria-selected=true]", text: "Image..."
    type :enter
    assert evaluate_script("window.imagePickerOpened === true"), "expected the file input to be clicked"
    attach_file "Add an image", Rails.public_path.join("icon.png").to_s
    assert_selector "[role=status]", text: "Image added to the body."

    markdown = <<~MARKDOWN
      ## Why we moved to Postgres
      We had **three** reasons:
      - cost
        - hardware
        - licences
      - speed

      ```mermaid
      flowchart LR
        app --> db[(Postgres)]
      ```
      ![icon](#{Upload.last.url})
    MARKDOWN
    assert_body markdown
    assert_empty policy_violations
    take_screenshot

    click_button "Save draft"

    assert_selector ".post-status", text: "Draft"
    assert_equal markdown, Post.sole.body.gsub("\r\n", "\n")
    assert_selector ".post-body h2", text: "Why we moved to Postgres"
    assert_selector ".post-body strong", text: "three"
    assert_selector ".post-body > ul > li > ul > li", count: 2
    assert_selector ".post-body pre.mermaid svg", text: "Postgres"
    assert_selector ".post-body img[src='#{Upload.last.url}']"
    assert_empty policy_violations
    take_screenshot
  end

  test "Tab and Shift+Tab indent, and Escape then Tab leaves the editor" do
    click_link "Write a post"

    assert_equal "Tab indents. Press Escape, then Tab, to leave the editor.", editor["aria-description"]
    editor.click
    type "- one", :enter, "two", :tab
    assert_body "- one\n  - two"
    type [ :shift, :tab ]
    assert_body "- one\n- two"
    assert editor_focused?

    type :escape, :tab

    assert_not editor_focused?
    assert_body "- one\n- two"

    # The label leads back in, to where the cursor was.
    find("label", text: "Body").click
    assert editor_focused?
    type "!"
    assert_body "- one\n- two!"
  end

  test "the slash menu lists the blocks a post renders, filters, and turns the line into one" do
    click_link "Write a post"

    editor.click
    type "/"
    assert_equal [ "Text", "Heading 1", "Heading 2", "Heading 3", "Bullet list", "Numbered list", "To-do", "Quote", "Code block", "Mermaid diagram", "Image...", "Divider" ],
      all("#slash-menu .slash__label").map(&:text)
    type :escape
    assert_no_selector "#slash-menu"
    type :backspace, "Ship it /todo", :enter
    assert_body "- [ ] Ship it"
    type [ :control, "z" ]
    assert_body "Ship it /todo"
  end

  test "pasted text and Shift+Enter keep their line breaks" do
    click_link "Write a post"

    editor.click
    type "start ", [ :shift, :enter ]
    paste "one\ntwo\n\nthree /code"

    assert_no_selector "#slash-menu"
    assert_body "start \none\ntwo\n\nthree /code"
    assert_selector ".lp__line", count: 5
  end

  # Dictation and text expanders hand over several lines as one insertion.
  test "several lines inserted as one piece keep their line breaks" do
    click_link "Write a post"

    editor.click
    page.driver.browser.execute_cdp("Input.insertText", text: "## One\ntwo\n\nthree")

    assert_body "## One\ntwo\n\nthree"
    assert_selector ".lp__line", count: 4
  end

  test "a slash in a code block stays text" do
    click_link "Write a post"

    editor.click
    type "/code", :enter, "ls /t", :enter

    assert_no_selector "#slash-menu"
    assert_body "```\nls /t\n\n```"
  end

  test "a saved post opens in the editor, keeps its text and takes an image at the end when it was not clicked into" do
    record = users(:one).posts.create!(title: "Kept", body: "First <b>line</b>\r\n\r\nLast line")
    visit edit_post_path(record.slug)

    assert_selector ".lp .lp__line", text: "First <b>line</b>"
    assert_no_selector ".lp b"
    attach_file "Add an image", Rails.public_path.join("icon.png").to_s
    assert_selector "[role=status]", text: "Image added to the body."
    assert_body "First <b>line</b>\n\nLast line\n![icon](#{Upload.last.url})\n"
  end

  test "going back to the form with Turbo gives one working editor" do
    click_link "Write a post"
    editor.click
    type "kept"
    click_link "Posts"
    assert_selector "h1", text: "Posts"

    go_back

    assert_selector "[role=textbox]", count: 1
    assert_selector ".lp__sr", count: 1, visible: :all
    editor.click
    type :end, " and more"
    assert_body(/ and more/)
  end

  private
    def type(*keys)
      page.driver.browser.action.then do |actions|
        keys.each do |key|
          case key
          when Array then actions.key_down(key.first).send_keys(key.last).key_up(key.first)
          when :down then actions.send_keys(:arrow_down)
          else actions.send_keys(key)
          end
        end
        actions.perform
      end
    end

    def editor_focused?
      evaluate_script("document.activeElement.getAttribute('role') === 'textbox'")
    end
end
