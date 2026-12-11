require "test_helper"

# No browser is turned away for its age: reading needs nothing a recent browser alone has.
class OldBrowserTest < ActionDispatch::IntegrationTest
  USER_AGENTS = {
    "iOS 16.6 Safari" => "Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1",
    "Chrome 118" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/118.0.0.0 Safari/537.36"
  }.freeze

  USER_AGENTS.each do |browser, user_agent|
    test "the home page answers #{browser}" do
      get root_path, headers: { "User-Agent" => user_agent }

      assert_response :ok
      assert_select "h1", "Architecture decisions, written down by the people who made them."
    end
  end
end
