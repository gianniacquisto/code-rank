require "test_helper"
require "capybara/selenium/driver"

# Capybara 3.40 ends a Chrome session reset by clearing storage for the origin
# "*", which current Chrome rejects ("* is not a valid URL"), erroring every
# system test in teardown. Clear the cookies instead. Local storage then survives
# between tests; the app does not use it. Drop this once Capybara is fixed.
module ClearCookiesOnReset
  private
    def execute_cdp(command, params = {})
      return super("Network.clearBrowserCookies") if command == "Storage.clearDataForOrigin" && params[:origin] == "*"

      super
    end
end
Capybara::Selenium::Driver::ChromeDriver.prepend ClearCookiesOnReset

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ]

  private
    # The post form's live editor. Its text is kept in the hidden #post_body.
    def editor
      find("[role=textbox]")
    end

    # Replaces the body with a real paste, as an author bringing text along does:
    # no menu or list handling runs.
    def fill_in_body(text)
      paste text, over: "selectAll"
      assert_body text
    end

    def paste(text, over: nil)
      editor.click
      grant_clipboard
      evaluate_async_script("navigator.clipboard.writeText(arguments[0]).then(arguments[1])", text)
      # An editing command rather than a shortcut, which differs between systems.
      [ over, "paste" ].compact.each do |command|
        page.driver.browser.execute_cdp("Input.dispatchKeyEvent", type: "keyDown", key: "Unidentified", commands: [ command ])
      end
    end

    def grant_clipboard
      page.driver.browser.execute_cdp("Browser.grantPermissions", origin: current_url[%r{\A\w+://[^/]+}], permissions: %w[clipboardReadWrite clipboardSanitizedWrite])
    end

    def assert_body(text, message = nil)
      assert_field "post_body", with: text, visible: :hidden
    rescue Minitest::Assertion => error
      raise error.class, [ message, error.message ].compact.join("\n")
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
