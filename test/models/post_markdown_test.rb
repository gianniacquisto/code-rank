require "test_helper"

class PostMarkdownTest < ActiveSupport::TestCase
  test "renders GitHub flavoured markdown" do
    doc = render_markdown("| a |\n|---|\n| 1 |\n\n~~old~~\n\n- [x] done\n")

    assert_equal "1", doc.at_css("table td").text
    assert_equal "old", doc.at_css("del").text
    assert doc.at_css("li input[type=checkbox][checked][disabled]")
  end

  test "every link carries rel nofollow ugc: written, bare, footnote and heading anchors" do
    doc = render_markdown("# Title\n\n[a](https://example.com/a) www.example.com <https://example.com/b> [rel](/posts/x) note[^1]\n\n[^1]: [c](https://example.com/c)\n")

    links = doc.css("a")
    assert_operator links.size, :>=, 8
    assert_equal [ "nofollow ugc" ], links.map { |link| link["rel"] }.uniq
  end

  test "raw HTML and script URLs do not get through" do
    doc = render_markdown(<<~MD)
      <script>alert(1)</script>

      text <img src=x onerror=alert(1)> <a href="https://example.com" onclick="x()">raw</a> <span style="color:red">s</span>

      [js](javascript:alert(1)) [data](data:text/html;base64,PHNjcmlwdD4=)

      <style>body{display:none}</style>
    MD

    assert_empty doc.css("script, style, img, span, [onerror], [onclick], [style]")
    assert_empty doc.css("a").filter_map { |link| link["href"] }.grep(/\A\s*(javascript|data):/i)
    assert_not_includes doc.css("a").map(&:text), "raw"
  end

  test "an image from another host becomes a plain link, and a local one stays" do
    doc = render_markdown(<<~MD)
      ![a chart](https://example.com/chart.png)

      ![](//example.com/p.png)

      [![badge](https://example.com/b.svg)](https://example.com/build)

      ![mine](/uploads/mine.png)

      ![inline](data:image/png;base64,AAAA)
    MD

    assert_equal [ "/uploads/mine.png" ], doc.css("img").map { |image| image["src"] }
    assert_equal "a chart", doc.at_css("a[href='https://example.com/chart.png'][rel='nofollow ugc']").text
    assert_equal "//example.com/p.png", doc.at_css("a[href='//example.com/p.png']").text
    assert_equal "badge", doc.at_css("a[href='https://example.com/build']").text
    assert_empty doc.css("a a")
    assert_includes doc.text, "inline"
  end

  test "headings get unique ids and a link to themselves" do
    doc = render_markdown("## What we learned\n\n## What we learned\n\n### 日本\n")

    assert_equal %w[h-what-we-learned h-what-we-learned-1 h-日本], doc.css("h2, h3").map { |heading| heading["id"] }
    assert_equal "#h-what-we-learned-1", doc.css("h2").last.at_css("a.anchor")["href"]
  end

  test "a mermaid fence becomes a diagram block holding its source" do
    markdown = PostMarkdown.new("```mermaid\ngraph TD\n  A[\"<b>\"] --> B\n```\n")

    assert markdown.diagram?
    assert_equal "graph TD\n  A[\"<b>\"] --> B\n", Nokogiri::HTML5.fragment(markdown.to_html).at_css("pre.mermaid").text
  end

  test "other code stays code, with no diagram and no inline styles" do
    markdown = PostMarkdown.new("```ruby\nputs 1\n```\n\n`mermaid`\n")

    assert_not markdown.diagram?
    assert_includes markdown.to_html, "puts 1"
    assert_not_includes markdown.to_html, "style="
  end

  test "deeply nested markdown renders" do
    [ "> " * 99, "> " * 600, "> " * 5000, "- " * 99, "*_" * 600 ].each do |nesting|
      assert_includes PostMarkdown.new("#{nesting}deep").to_html, "deep", "#{nesting.first(4).inspect} x #{nesting.size / 2}"
    end
  end

  # The body renders on every request, so what one body can cost is bounded.
  # The time limits are several times what the render takes, and a fraction of what quadratic work takes.
  test "thousands of identical headings get their ids quickly" do
    doc = assert_renders_within(5) { render_markdown("## a\n" * 9000) }

    assert_equal %w[h-a h-a-1 h-a-8999], doc.css("h2").to_a.values_at(0, 1, -1).map { |heading| heading["id"] }
  end

  test "a heading id skips one that another heading already has" do
    doc = render_markdown("## a-1\n\n## a\n\n## a\n\n## a\n")

    assert_equal %w[h-a-1 h-a h-a-2 h-a-3], doc.css("h2").map { |heading| heading["id"] }
  end

  test "thousands of images from another host become links quickly" do
    doc = assert_renders_within(3) { render_markdown("![](//a)" * 12_000) }

    assert_equal 12_000, doc.css("a").size
  end

  test "a body that would expand into a huge page is shown as its source" do
    {
      "wide table" => "|a" * 2000 + "|\n" + "|-" * 2000 + "|\n" + "x\n" * 500,
      "footnote references" => "[^a]" * 20_000 + "\n\n[^a]: x\n",
      "paragraphs" => "x\n\n" * 20_000
    }.each do |name, source|
      doc = assert_renders_within(5) { render_markdown(source) }

      assert_equal [ "pre" ], doc.element_children.map(&:name), name
      assert_equal source, doc.at_css("pre").text, name
    end
  end

  # The renderer itself is slow on these, before there is any HTML to measure.
  test "a table with thousands of columns is shown as its source without being rendered" do
    source = "|" * 16_000 + "a|\n" + "|-" * 16_000 + "|\n" + "x\n" * 26_000

    doc = assert_renders_within(3) { render_markdown(source[0, 100_000]) }

    assert_equal source[0, 100_000], doc.at_css("pre").text
  end

  test "a long post with a big table still renders" do
    source = "## Part\n\nSome *prose* with a [link](https://example.com).\n\n" * 300 + "|a|b|c|d|\n|-|-|-|-|\n" + "|1|2|3|4|\n" * 500

    doc = render_markdown(source)

    assert_equal [ 300, 501 ], [ doc.css("h2").size, doc.css("tr").size ]
  end

  private
    def assert_renders_within(seconds)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      result = yield
      assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, seconds
      result
    end

    def render_markdown(source)
      Nokogiri::HTML5.fragment(PostMarkdown.new(source).to_html)
    end
end
