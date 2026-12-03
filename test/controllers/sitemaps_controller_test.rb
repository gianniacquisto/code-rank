require "test_helper"

class SitemapsControllerTest < ActionDispatch::IntegrationTest
  SITEMAP_PATH = "/sitemap/sitemap.xml"
  SITEMAP_NAMESPACE = "http://www.sitemaps.org/schemas/sitemap/0.9"

  CRAWLER_USER_AGENTS = {
    "Googlebot" => "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)",
    "Bingbot" => "Mozilla/5.0 (compatible; bingbot/2.0; +http://www.bing.com/bingbot.htm)",
    "no user agent" => nil
  }

  test "signed out visitor gets a urlset listing only the root URL" do
    get SITEMAP_PATH

    assert_response :success
    assert_equal "application/xml", response.media_type

    document = Nokogiri::XML(response.body) { |config| config.strict }
    assert_equal "urlset", document.root.name
    assert_equal SITEMAP_NAMESPACE, document.root.namespace.href

    locations = document.xpath("//s:url/s:loc", s: SITEMAP_NAMESPACE).map(&:text)
    assert_equal [ root_url ], locations
    assert_equal "1.0", document.at_xpath("//s:priority", s: SITEMAP_NAMESPACE).text
    assert_equal "daily", document.at_xpath("//s:changefreq", s: SITEMAP_NAMESPACE).text
  end

  test "lists no technology URLs" do
    assert Technology.exists?

    get SITEMAP_PATH

    assert_response :success
    assert_no_match %r{/technologies/}, response.body
  end

  CRAWLER_USER_AGENTS.each do |name, user_agent|
    test "serves #{name}" do
      get SITEMAP_PATH, headers: { "User-Agent" => user_agent }

      assert_response :success
    end
  end

  test "answers a repeat request with 304" do
    get SITEMAP_PATH
    etag = response.headers["ETag"]
    assert etag.present?

    get SITEMAP_PATH, headers: { "If-None-Match" => etag }

    assert_response :not_modified
  end

  test "is publicly cacheable for at most an hour" do
    get SITEMAP_PATH

    cache_control = response.headers["Cache-Control"]
    assert_includes cache_control, "public"
    assert_operator cache_control[/max-age=(\d+)/, 1].to_i, :<=, 1.hour.to_i
    assert_match(/max-age=\d+/, cache_control)
  end
end
