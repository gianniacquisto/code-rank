require "test_helper"

class SitemapsControllerTest < ActionDispatch::IntegrationTest
  SITEMAP_PATH = "/sitemap/sitemap.xml"
  SITEMAP_NAMESPACE = "http://www.sitemaps.org/schemas/sitemap/0.9"

  CRAWLER_USER_AGENTS = {
    "Googlebot" => "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)",
    "Bingbot" => "Mozilla/5.0 (compatible; bingbot/2.0; +http://www.bing.com/bingbot.htm)",
    "no user agent" => nil
  }

  test "signed out visitor gets a urlset of the root URL, the post and topic indexes, the licences page, every topic page and every technology page" do
    get SITEMAP_PATH

    assert_response :success
    assert_equal "application/xml", response.media_type

    document = Nokogiri::XML(response.body) { |config| config.strict }
    assert_equal "urlset", document.root.name
    assert_equal SITEMAP_NAMESPACE, document.root.namespace.href

    locations = document.xpath("//s:url/s:loc", s: SITEMAP_NAMESPACE).map(&:text)
    assert_equal [ root_url, posts_url, topics_url, license_url, *topic_urls, *technology_urls ], locations
    assert_equal "1.0", document.at_xpath("//s:priority", s: SITEMAP_NAMESPACE).text
    assert_equal "daily", document.at_xpath("//s:changefreq", s: SITEMAP_NAMESPACE).text
  end

  test "lists every technology page, which a signed-out visitor gets" do
    Technology.insert!({ name: "Late", reviewed: true })

    get SITEMAP_PATH

    document = Nokogiri::XML(response.body) { |config| config.strict }
    entry = document.at_xpath("//s:url[s:loc='#{technology_url(technologies(:rails))}']", s: SITEMAP_NAMESPACE)
    assert_equal technologies(:rails).updated_at.utc.iso8601, entry.at_xpath("s:lastmod", s: SITEMAP_NAMESPACE).text
    assert_equal "0.8", entry.at_xpath("s:priority", s: SITEMAP_NAMESPACE).text
    assert_equal "weekly", entry.at_xpath("s:changefreq", s: SITEMAP_NAMESPACE).text

    pages = document.xpath("//s:url/s:loc", s: SITEMAP_NAMESPACE).map(&:text).grep(%r{/technologies/})
    assert_equal Technology.count, pages.size
    pages.each do |page|
      get page
      assert_response :success, page
    end
  end

  test "lists published posts, and no drafts or removed ones" do
    published = create_post("Public")
    create_post("Draft", publish: false)
    create_post("Gone").removed!

    get SITEMAP_PATH

    document = Nokogiri::XML(response.body) { |config| config.strict }
    assert_equal [ root_url, posts_url, topics_url, license_url, *topic_urls, *technology_urls, post_url(published) ], document.xpath("//s:url/s:loc", s: SITEMAP_NAMESPACE).map(&:text)
    assert_equal published.updated_at.utc.iso8601, document.xpath("//s:lastmod", s: SITEMAP_NAMESPACE).last.text
  end

  test "the ETag changes when a post is published, edited or removed" do
    etags = []
    fetch = -> { get SITEMAP_PATH; etags << response.headers["ETag"] }

    fetch.call
    published = create_post("Public")
    fetch.call
    travel(1.minute) { published.update!(body: "edited") }
    fetch.call
    published.removed!
    fetch.call

    assert_equal etags[0..2].uniq, etags[0..2]
    assert_equal etags.first, etags.last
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

  private
    def topic_urls
      Topic.order(:id).map { |topic| topic_url(topic) }
    end

    def technology_urls
      Technology.order(:id).map { |technology| technology_url(technology) }
    end

    def create_post(title, publish: true)
      users(:one).posts.create!(title: title, body: "b").tap { |post| assert post.publish if publish }
    end
end
