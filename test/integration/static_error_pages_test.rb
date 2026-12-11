require "test_helper"

# The static error pages render without the app, so each carries a way home.
class StaticErrorPagesTest < ActionDispatch::IntegrationTest
  %w[400 404 422 500].each do |code|
    test "/#{code}.html answers 200 and links home" do
      get "/#{code}.html"

      assert_response :ok
      assert_select "a[href='/']"
    end
  end
end
