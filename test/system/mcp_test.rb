require "application_system_test_case"

class McpSystemTest < ApplicationSystemTestCase
  test "the home page says how to connect an agent, and fits a 375px screen" do
    # Headless Chrome keeps its window wider than 375px, so the viewport is emulated.
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 375, height: 800, deviceScaleFactor: 1, mobile: false)

    visit root_path

    assert_selector "h2", text: "Connect your agent"
    assert_selector "pre code", text: "claude mcp add --transport http code-rank"
    assert_equal 375, evaluate_script("window.innerWidth")
    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, 375
    execute_script "document.querySelector('.mcp-connect').scrollIntoView()"
    take_screenshot
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
