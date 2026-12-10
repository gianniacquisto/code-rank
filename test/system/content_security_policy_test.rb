require "application_system_test_case"

# A real browser decides what the Content Security Policy lets through, which the
# header assertions in test/integration cannot show.
class ContentSecurityPolicySystemTest < ApplicationSystemTestCase
  test "styles and scripts apply under the policy, across a Turbo visit and a failed sign-in" do
    visit technologies_path

    assert_equal "rgb(14, 17, 16)", computed_style("body", "backgroundColor"), "expected the stylesheet to apply"
    assert_selector "body" # the page is in before its fonts are asked about
    assert page.document.synchronize { evaluate_script("document.fonts.check('15px \"JetBrains Mono\"') && [...document.fonts].some(font => font.family.includes('JetBrains') && font.status === 'loaded')") || raise(Capybara::ExpectationNotMet, "expected the self-hosted font to load") }
    assert evaluate_script("typeof window.Turbo === 'object'"), "expected the importmap modules to run"
    execute_script "window.sameDocument = true"

    click_link "rails"
    assert_selector "h1", text: "rails"
    assert evaluate_script("window.sameDocument === true"), "expected Turbo visits, not full page loads"
    assert evaluate_script(<<~JS), "expected Turbo's nonced progress bar styles to apply"
      [...document.querySelectorAll("style")].some(style => style.textContent.includes("turbo-progress-bar") && style.sheet !== null)
    JS
    assert_empty policy_violations

    # The button turns Turbo off, so this is a full page load.
    OmniAuth.config.mock_auth[:github] = :invalid_credentials
    within(".nav-auth") { click_button "Sign in with GitHub" }

    assert_selector ".flash-alert", text: "GitHub sign-in did not complete. Try again."
    assert_equal "rgb(255, 138, 128)", computed_style(".flash-alert", "color")
    assert_empty policy_violations

    take_screenshot
  end

  private
    def computed_style(selector, property)
      evaluate_script("getComputedStyle(document.querySelector(arguments[0]))[arguments[1]]", selector, property)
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
