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
end
