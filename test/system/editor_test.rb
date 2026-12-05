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

  # Off the caret's line the markers are hidden, and the browser's own editing
  # takes hidden text along with what it removes.
  LINKED = "see [docs](https://x.test/p)"

  test "Backspace and Delete across a line break keep the neighbouring line's markers" do
    click_link "Write a post"

    [ LINKED, "a **bold**", "a `code`", "a ~~gone~~" ].each do |above|
      fill_in_body "#{above}\nnext"
      select_source above.length + 1
      type :backspace
      assert_body "#{above}next"
    end

    [ "## Head", "- item", "> said", "**bold** word", "[docs](https://x.test/p) there" ].each do |below|
      fill_in_body "one\n#{below}"
      select_source 3
      type :delete
      assert_body "one#{below}"
    end
  end

  test "deleting a word or a line's start at a line break keeps the markers" do
    click_link "Write a post"

    fill_in_body "#{LINKED}\nnext"
    select_source LINKED.length + 1
    edit "deleteWordBackward"
    assert_body "#{LINKED}next"

    fill_in_body "one\n## Head"
    select_source 3
    edit "deleteWordForward"
    assert_body "one## Head"
  end

  # On the cursor's line every marker is drawn, so a delete at a bare cursor
  # inside a line is the browser's own and must match a plain textarea.
  DELETES = %w[deleteBackward deleteForward deleteWordBackward deleteWordForward deleteToBeginningOfLine deleteToEndOfLine].freeze

  test "deleting a character, a word or to a line's edge inside a line matches a plain textarea" do
    click_link "Write a post"
    body = "## Head\nhello world\na 😀 b **bo😀ld** [docs](https://x.test/p) end\nlast"

    [ "hello world\n", " world", "😀 b", " b **", "ld**", " end", "x.test" ].each do |marker|
      at = utf16(body, body.index(marker) + (marker.start_with?("hello") ? marker.length - 1 : 1))
      DELETES.each do |name|
        fill_in_body body
        select_source at
        edit name
        assert_body textarea_after(body, at, name), "#{name} at #{at}"
      end
    end
  end

  # A random walk of edits, each checked against a plain textarea given the
  # same text, cursor and command.
  test "random edits at a bare cursor match a plain textarea" do
    click_link "Write a post"
    random = Random.new(38)
    lines = [ "## Head 😀", "plain words here", "- **bold** item", "see [docs](https://x.test/p) now", "> quote 🎉 it", "`code` and ~~gone~~", "" ]
    body = Array.new(5) { lines.sample(random: random) }.join("\n")
    fill_in_body body

    30.times do |round|
      at = utf16(body, random.rand(body.length + 1))
      name = (DELETES + %w[insertText]).sample(random: random)
      expected = textarea_after(body, at, name)
      select_source at
      name == "insertText" ? type("x") : edit(name)
      assert_body expected, "round #{round}: #{name} at #{at} in #{body.inspect}"
      body = expected
    end
  end

  test "Return confirming an input method's candidate does not add a line" do
    click_link "Write a post"
    editor.click
    type "abc"
    page.driver.browser.execute_cdp("Input.imeSetComposition", text: "ni", selectionStart: 2, selectionEnd: 2)
    page.driver.browser.execute_cdp("Input.insertText", text: "に")
    # Safari's order: the composition has ended when the confirming Return's
    # keydown arrives, marked by keyCode 229.
    execute_script(<<~JS)
      document.querySelector("[role=textbox]").dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", keyCode: 229, bubbles: true, cancelable: true }))
    JS

    assert_body "abcに"
    assert_equal "abcに", editor.text
  end

  test "text composed over Select All replaces every marker" do
    click_link "Write a post"
    body = "# Head\nmiddle\nlast"
    fill_in_body body
    select_source body.length
    command "selectAll"

    page.driver.browser.execute_cdp("Input.imeSetComposition", text: "xin", selectionStart: 3, selectionEnd: 3)
    page.driver.browser.execute_cdp("Input.insertText", text: "新")

    assert_body "新"
  end

  test "typing, Backspace, Return and paste over a selection across lines replace only the selection" do
    click_link "Write a post"
    body = "## Head\n#{LINKED}\n- **bold** item"
    from = body.index("docs")
    to = body.index("bold")

    { [ "X" ] => "X", [ :backspace ] => "", [ :delete ] => "", [ :enter ] => "\n" }.each do |keys, put|
      fill_in_body body
      select_source from, to
      type(*keys)
      assert_body body[0...from] + put + body[to..]
    end

    fill_in_body body
    select_source from, to
    paste_here "pasted"
    assert_body body[0...from] + "pasted" + body[to..]
  end

  test "text composed over a selection across lines replaces only the selection" do
    click_link "Write a post"
    body = "#{LINKED}\n**bold** word"
    fill_in_body body
    from = body.index("docs")
    to = body.index("word")
    select_source from, to

    page.driver.browser.execute_cdp("Input.imeSetComposition", text: "ni", selectionStart: 2, selectionEnd: 2)
    page.driver.browser.execute_cdp("Input.insertText", text: "に")

    assert_body body[0...from] + "に" + body[to..]
  end

  test "copy and cut across lines carry the markdown, so pasting it back restores the body" do
    click_link "Write a post"
    body = "## Head\n#{LINKED}\n- **bold** item\nlast"
    chosen = body[0...body.index("last")]

    fill_in_body body
    select_source 0, chosen.length
    command "copy"
    assert_equal chosen, clipboard
    assert_body body

    command "cut"
    assert_body "last"
    assert_equal chosen, clipboard

    command "paste"
    assert_body body
  end

  # The browser's own selection stops at the text it draws.
  test "selecting everything, or lines from their first to their last drawn character, takes their markers" do
    click_link "Write a post"
    body = "## Head\nmiddle\nsee [docs](https://x.test/p)"

    fill_in_body body
    select_source body.index("middle")
    command "selectAll"
    command "copy"
    assert_equal body, clipboard
    type :backspace
    assert_body ""

    fill_in_body body
    select_source body.index("middle")
    select_drawn [ 1, "Head" ], [ 3, "docs" ]
    command "copy"
    assert_equal body, clipboard
  end

  test "the page follows the cursor down and back up a long body" do
    click_link "Write a post"
    editor.click
    type "top"
    80.times { type [ :shift, :enter ] }
    type "bottom"

    assert caret_on_screen?, "expected the page to scroll down to the cursor"

    select_source 0
    execute_script "window.scrollTo(0, document.body.scrollHeight)"
    type "!"
    assert caret_on_screen?, "expected the page to scroll up to the cursor"
  end

  # The Edit and context menus' Undo is the browser's, not a key the editor sees.
  test "Undo from the browser's menu undoes the body, not another field" do
    click_link "Write a post"
    fill_in "Title", with: "Kept"
    editor.click
    type "one"

    command "undo"

    assert_body ""
    assert_field "Title", with: "Kept"
  end

  test "dragging a selection moves its markdown, within the body and out of it" do
    click_link "Write a post"
    body = "#{LINKED}\n**bold** word\nend"

    fill_in_body body
    select_source 0, body.index("end")
    drag_selection_to ".lp__line:nth-child(3)", edge: :right
    assert_body "end#{body[0...body.index("end")]}"

    fill_in "Title", with: ""
    fill_in_body body
    select_source body.index("see"), body.index("\nend")
    drag_selection_to "#post_title"
    assert_field "Title", with: "#{LINKED} **bold** word"
    assert_body "\nend"
  end

  private
    # Selects by offsets in the markdown, hidden markers counted, and waits for
    # the editor to draw the focus line.
    def select_source(from, to = from)
      editor.click
      execute_script(<<~JS, from, to)
        const [from, to] = arguments
        const root = document.querySelector("[role=textbox]")
        const point = offset => {
          const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT)
          let node, seen = 0
          while ((node = walker.nextNode())) {
            if (offset < seen + node.length) return [node, offset - seen]
            seen += node.length
          }
        }
        window.getSelection().setBaseAndExtent(...point(from), ...point(to))
      JS
      line = evaluate_script("document.querySelector('#post_body').value").slice(0, to).count("\n")
      assert_selector ".lp__line:nth-child(#{line + 1}).lp__line--active"
    end

    # From the first character of one drawn word to the last of another, as a
    # mouse selects: the hidden markers around them stay outside.
    def select_drawn(from, to)
      execute_script(<<~JS, from, to)
        const text = ([line, word]) => {
          const row = document.querySelectorAll(".lp__line")[line - 1]
          const walker = document.createTreeWalker(row, NodeFilter.SHOW_TEXT)
          let node
          while ((node = walker.nextNode())) if (node.nodeValue.includes(word)) return [node, node.nodeValue.indexOf(word)]
        }
        const [start, at] = text(arguments[0])
        const [end, until] = text(arguments[1])
        window.getSelection().setBaseAndExtent(start, at, end, until + arguments[1][1].length)
      JS
    end

    def caret_on_screen?
      evaluate_script(<<~JS)
        (() => {
          const box = document.querySelector(".lp__line--active").getClientRects()[0]
          return box.top >= 0 && box.bottom <= window.innerHeight
        })()
      JS
    end

    # An editing command rather than a shortcut, which differs between systems.
    def command(name)
      page.driver.browser.execute_cdp("Input.dispatchKeyEvent", type: "keyDown", key: "Unidentified", commands: [ name ])
    end
    alias_method :edit, :command

    # A character offset as the browser counts it, in UTF-16 units.
    def utf16(text, at)
      text[0...at].encode("UTF-16LE").bytesize / 2
    end

    # What a plain textarea holds after the same command at the same cursor
    # (in UTF-16 units). insertText types an x.
    def textarea_after(text, at, name)
      execute_script(<<~JS, text, at)
        const area = document.createElement("textarea")
        area.id = "plain"
        area.cols = 200
        document.body.append(area)
        area.value = arguments[0]
        area.focus()
        area.setSelectionRange(arguments[1], arguments[1])
      JS
      name == "insertText" ? type("x") : command(name)
      evaluate_script("document.getElementById('plain').value").tap do
        execute_script("document.getElementById('plain').remove()")
      end
    end

    def clipboard
      evaluate_async_script("navigator.clipboard.readText().then(arguments[0])")
    end

    def paste_here(text)
      grant_clipboard
      evaluate_async_script("navigator.clipboard.writeText(arguments[0]).then(arguments[1])", text)
      command "paste"
    end

    # Takes hold of the selection's first visible line and lets go on the target.
    def drag_selection_to(selector, edge: nil)
      start = evaluate_script(<<~JS)
        (() => {
          const box = window.getSelection().getRangeAt(0).getClientRects()[0]
          return [Math.round(box.left + Math.min(box.width / 2, 10)), Math.round(box.top + box.height / 2)]
        })()
      JS
      finish = evaluate_script(<<~JS, selector, edge.to_s)
        (() => {
          const element = document.querySelector(arguments[0])
          const boxes = element.getClientRects()
          const box = boxes[0]
          const x = arguments[1] === "right" ? box.right + 40 : box.left + box.width / 2
          return [Math.round(x), Math.round(box.top + box.height / 2)]
        })()
      JS
      # Held first: a quick move would select instead of dragging.
      page.driver.browser.action
        .move_to_location(*start).pointer_down(:left).pause(duration: 0.5)
        .move_to_location(start[0] + 15, start[1] + 5)
        .move_to_location(*finish).pointer_up(:left).perform
    end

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
