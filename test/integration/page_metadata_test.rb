require "test_helper"

class PageMetadataTest < ActionDispatch::IntegrationTest
  HOME_DESCRIPTION = "Code Rank is open knowledge on technology choices: practitioners write up what they built and why they chose its parts, " \
    "and anyone, people or AI agents, can read it."

  setup do
    @author = users(:one)
    @author.update!(created_at: 1.year.ago, name: "User One")
  end

  test "every page declares its language" do
    get root_path

    assert_select "html[lang=en]"
  end

  test "pages carry a title, and the default description when they have none of their own" do
    get root_path

    assert_select "title", "Code Rank"
    assert_select "meta[name=description][content=?]", HOME_DESCRIPTION

    get posts_path

    assert_select "title", "Posts - Code Rank"
    assert_select "meta[name=description][content=?]", HOME_DESCRIPTION
    assert_select "meta[property='og:image'][content=?]", "http://www.example.com/og-image.png"
    assert_select "meta[name='twitter:card'][content=?]", "summary_large_image"
  end

  test "a post page describes itself by its summary and carries Open Graph tags and the share image" do
    post = publish("How we deploy", summary: "One box, one database.")

    get post_path(post)

    assert_select "title", "How we deploy - Code Rank"
    assert_select "meta[name=description][content=?]", "One box, one database."
    assert_select "meta[property='og:title'][content=?]", "How we deploy"
    assert_select "meta[property='og:description'][content=?]", "One box, one database."
    assert_select "meta[property='og:url'][content=?]", post_url(post)
    assert_select "meta[property='og:type'][content=?]", "article"
    assert_select "meta[property='og:site_name'][content=?]", "Code Rank"
    assert_select "meta[property='og:image'][content=?]", "http://www.example.com/og-image.png"
  end

  test "a post without a summary describes itself by the default description" do
    post = publish("No summary", summary: nil)

    get post_path(post)

    assert_select "meta[name=description][content=?]", HOME_DESCRIPTION
    assert_select "meta[property='og:description'][content=?]", HOME_DESCRIPTION
  end

  test "the favicon is served as an ICO file with 16, 32 and 48 pixel images" do
    get "/favicon.ico"

    assert_response :success
    bytes = response.body.b
    assert_equal [ 0, 0, 1, 0 ], bytes[0, 4].unpack("C4")
    count = bytes[4, 2].unpack1("v")
    sizes = (0...count).map { |index| bytes[6 + index * 16, 1].unpack1("C") }
    assert_equal [ 16, 32, 48 ], sizes.sort
  end

  test "the logo and share image are served" do
    %w[/icon.svg /icon.png /og-image.png].each do |path|
      get path

      assert_response :success, path
    end
  end

  private
    def publish(title, summary:)
      @author.posts.create!(title: title, body: "b", summary: summary).tap { |post| assert post.publish }
    end
end
