require "application_system_test_case"

# Mermaid draws in the browser, under the Content Security Policy, so only a real
# browser shows whether a diagram renders.
class PostsSystemTest < ApplicationSystemTestCase
  DIAGRAMS = <<~MARKDOWN
    ## The pipeline

    ```mermaid
    flowchart LR
      web[Web app] --> queue[(Solid Queue)]
      click web "https://example.com/web"
    ```

    ```mermaid
    sequenceDiagram
      Browser->>Server: GET /posts
      Server-->>Browser: HTML
    ```
  MARKDOWN

  test "a signed-in user publishes a post with a diagram and a guest sees it drawn, also after a Turbo visit" do
    mock_github(uid: "1001", username: "user-one", avatar_url: "/icon.png")

    visit new_session_path
    within("main") { click_button "Sign in with GitHub" }
    click_link "Write a post"
    fill_in "Title", with: "How our queue works"
    fill_in "Summary", with: "One database, one queue."
    fill_in "Body", with: DIAGRAMS
    select "rails", from: "Technologies"
    click_button "Save draft"

    assert_selector ".post-status", text: "Draft"
    assert_diagrams_drawn
    click_link "Publish"
    assert_link "How licences work on Code Rank.", href: "/license"
    take_screenshot
    check "accept_license"
    click_button "Publish"

    assert_selector ".flash-notice", text: "Published."
    assert_diagrams_drawn
    path = current_path
    click_button "Sign out"
    assert_selector "nav button", text: "Sign in with GitHub"

    visit root_path
    execute_script "window.sameDocument = true"
    execute_script "Turbo.visit(arguments[0])", path

    assert_selector "article h1", text: "How our queue works"
    assert_diagrams_drawn
    assert_not evaluate_script("window.sameDocument === true"), "expected a full page load, for the page's own policy"
    assert_equal [ "nofollow ugc" ], evaluate_script("[...document.querySelectorAll('pre.mermaid a')].map(link => link.getAttribute('rel'))")
    assert_empty policy_violations

    take_screenshot

    execute_script "window.sameDocument = true"
    find("a[aria-label='Code Rank']").click
    assert_selector "h2", text: "Latest posts"
    assert_not evaluate_script("window.sameDocument === true"), "expected to leave the diagram page's policy behind"
  end

  # Mermaid draws labels as HTML, out of reach of the markdown allowlist. The author
  # also tries to loosen that from the diagram, by front matter and by directive.
  test "HTML in a diagram label stays text formatting: no form controls, images or inline styles" do
    payload = "<form action='https://github.com/login'><input type=password><button>Sign in</button></form>" \
      "<div style='height:900px;width:900px;background:red'>block</div><img src='/icon.png'><textarea>t</textarea>"
    loosen = '"dompurifyConfig": { "ADD_TAGS": ["form", "input"], "ADD_ATTR": ["style"] }'
    body = [
      "---\nconfig:\n  secure: []\n  #{loosen}\n---\nflowchart LR\n  a[\"#{payload}\"] -->|\"#{payload}\"| b[\"one<br><b>bold</b>\"]",
      "%%{init: { #{loosen} }}%%\nclassDiagram\n  class A[\"#{payload}\"]",
      "stateDiagram-v2\n  state \"<form><input><button>Sign in</button></form>\" as s",
      "erDiagram\n  A ||--o{ B : \"<form><input><button>Sign in</button></form>\""
    ].map { |diagram| "```mermaid\n#{diagram}\n```\n" }.join("\n")
    record = users(:one).posts.create!(title: "Labels", body: body)
    assert record.publish

    visit post_path(record)

    assert_selector "pre.mermaid svg", count: 4
    assert_selector "pre.mermaid svg b", text: "bold"
    assert_no_selector "pre.mermaid :is(form, input, button, select, textarea, img, iframe)", visible: :all
    assert_no_selector "pre.mermaid [style*='900px']", visible: :all
    take_screenshot
  end

  test "a post reads in a sans-serif body under headings in monospace, and its diagram is drawn dark" do
    record = users(:one).posts.create!(title: "Reading", body: DIAGRAMS)
    assert record.publish

    visit post_path(record)

    assert_selector "pre.mermaid svg", count: 2
    assert evaluate_script("getComputedStyle(document.querySelector('.post-body')).fontFamily").start_with?('"IBM Plex Sans"')
    assert evaluate_script("getComputedStyle(document.querySelector('.post-body h2')).fontFamily").start_with?('"JetBrains Mono"')
    # Mermaid's dark theme draws light text; its default theme draws near black.
    lightness = evaluate_script(<<~JS)
      (() => {
        const [r, g, b] = getComputedStyle(document.querySelector("pre.mermaid svg .nodeLabel, pre.mermaid svg text")).color.match(/\\d+/g).map(Number)
        return (r + g + b) / 3
      })()
    JS
    assert_operator lightness, :>, 128, "expected the diagram's text in the dark theme's light colour"
  end

  private
    def assert_diagrams_drawn
      assert_selector "pre.mermaid svg", count: 2
      assert_selector "pre.mermaid svg", text: "Solid Queue"
      # Mermaid's own stylesheet, which the strict policy would block.
      assert evaluate_script("[...document.querySelectorAll('pre.mermaid svg style')].every(style => style.sheet?.cssRules.length > 0)")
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
