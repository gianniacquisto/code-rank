require "test_helper"

class ContentSecurityPolicyTest < ActionDispatch::IntegrationTest
  test "anonymous pages send a strict policy" do
    get root_path

    assert_response :success
    policy = response.headers["Content-Security-Policy"]
    assert policy, "expected a Content-Security-Policy header"
    [
      "default-src 'self'", "script-src 'self' 'nonce-", "style-src 'self' 'nonce-",
      "img-src 'self' data: https://avatars.githubusercontent.com;", "font-src 'self'", "object-src 'none'", "base-uri 'self'",
      "form-action 'self' https://github.com;", "frame-ancestors 'none'"
    ].each { |directive| assert_includes policy, directive }
    assert_no_match(/unsafe-inline|unsafe-eval/, policy)
    # The only other hosts: GitHub avatars as images, and GitHub as the target of the sign-in form.
    assert_equal [ "https://avatars.githubusercontent.com", "https://github.com" ], policy.scan(/https:[^\s;]*/)
    assert_nil response.headers["Content-Security-Policy-Report-Only"]
  end

  test "the nonce is new on every request" do
    get root_path
    first = header_nonce
    get root_path

    assert_not_equal first, header_nonce
  end

  test "page tags carry the header nonce and nothing is styled inline" do
    get root_path

    assert_nonced_page
  end

  test "a flash alert is styled by class" do
    OmniAuth.config.mock_auth[:github] = :invalid_credentials
    sign_in_with_github
    follow_redirect!
    follow_redirect!

    assert_select "div.flash-alert", "GitHub sign-in did not complete. Try again."
    assert_nonced_page
  end

  test "the unsupported browser page keeps its styles under the policy" do
    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (Windows NT 10.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/60.0.0.0 Safari/537.36" }

    assert_response :not_acceptable
    assert_select "style[nonce=?]", header_nonce
  end

  private
    def header_nonce
      response.headers["Content-Security-Policy"].to_s[/script-src 'self' 'nonce-([^']+)'/, 1]
    end

    def assert_nonced_page
      nonce = header_nonce
      assert nonce, "expected a script nonce in the header"
      assert_select "[style]", false
      assert_select "script[type=importmap][nonce=?]", nonce
      assert_select "script[type=module][nonce=?]", nonce
      assert_select "link[rel=stylesheet][nonce=?]", nonce
      assert_select "meta[name=csp-nonce][content=?]", nonce
    end
end
