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
    click_link "CodeRank"
    assert_selector "h1", text: "Welcome to Code Rank"
    assert_not evaluate_script("window.sameDocument === true"), "expected to leave the diagram page's policy behind"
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
