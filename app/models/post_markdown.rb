# A post body as HTML: CommonMark/GFM with raw HTML left out, sanitized, then
# given what the post page needs. The markdown stays the source of truth.
class PostMarkdown
  OPTIONS = {
    # Nesting this deep is no real post, and the HTML parsers below give up at 400 elements.
    parse: { smart: false, max_nesting_depth: 100 },
    render: { unsafe: false, hardbreaks: false },
    # header_ids is off because its anchors do not point at the ids it writes.
    extension: { table: true, strikethrough: true, autolink: true, tasklist: true, tagfilter: true, footnotes: true, header_ids: nil, shortcodes: false }
  }.freeze

  TAGS = %w[a blockquote br code del em h1 h2 h3 h4 h5 h6 hr img input li ol p pre section strong sup table tbody td th thead tr ul].freeze
  ATTRIBUTES = %w[align alt aria-label checked class disabled href id lang src start title type].freeze
  LINK_REL = "nofollow ugc"

  # A body renders on every request, and a few kilobytes of markdown can expand into
  # megabytes of HTML (short table rows are padded, footnote references multiply).
  # Past either size the source is shown instead. Cleaning the HTML costs by the tag,
  # so the tags are counted too. Both are several times what a long post needs.
  MAX_HTML_BYTES = 500_000
  MAX_HTML_TAGS = 20_000
  # The renderer's own time grows with the square of a table's columns: a line with
  # more pipes than this is never handed to it as markdown.
  MAX_PIPES_PER_LINE = 200

  def initialize(source)
    @source = source.to_s
  end

  def to_html
    document.inner_html.html_safe
  end

  def diagram?
    document.at_css("pre.mermaid").present?
  end

  private
    def document
      # Held in one element: searching a bare fragment takes the square of its top-level nodes.
      @document ||= Nokogiri::HTML5.fragment("<div>#{sanitized_html}</div>", max_tree_depth: -1).child.tap do |fragment|
        contain_images(fragment)
        mark_diagrams(fragment)
        anchor_headings(fragment)
        fragment.css("a").each { |link| link["rel"] = LINK_REL }
      end
    end

    def sanitized_html
      return source_block if @source.each_line.any? { |line| line.count("|") > MAX_PIPES_PER_LINE }

      # No syntax highlighter: it styles inline, which the Content Security Policy blocks.
      html = Commonmarker.to_html(@source, options: OPTIONS, plugins: { syntax_highlighter: nil })
      return source_block if html.bytesize > MAX_HTML_BYTES || html.count("<") > MAX_HTML_TAGS

      Rails::HTML5::SafeListSanitizer.new.sanitize(html, tags: TAGS, attributes: ATTRIBUTES)
    rescue Commonmarker::NestingDepthExceededError
      source_block
    end

    def source_block
      "<pre>#{ERB::Util.html_escape(@source)}</pre>"
    end

    # Only images served by this site are shown. Any other becomes a link to it,
    # or its text where it already is inside a link or has no linkable address.
    def contain_images(fragment)
      fragment.css("img").each do |image|
        source = image["src"].to_s
        next if source.match?(%r{\A/(?![/\\])})

        text = image["alt"].presence || source
        if source.match?(%r{\A(https?:)?//}i) && image.ancestors.none? { |ancestor| ancestor.name == "a" }
          link = image.document.create_element("a", text, href: source)
          image.replace(link)
        else
          image.replace(image.document.create_text_node(text))
        end
      end
    end

    def mark_diagrams(fragment)
      fragment.css("pre[lang=mermaid]").each do |block|
        diagram = block.document.create_element("pre", block.text, class: "mermaid")
        block.replace(diagram)
      end
    end

    def anchor_headings(fragment)
      taken = Set.new
      # The last number given to each base, so repeated headings do not count up from 1 again.
      numbers = Hash.new(0)
      fragment.css("h1, h2, h3, h4, h5, h6").each do |heading|
        base = "h-#{heading.text.strip.downcase.gsub(/[^\p{Word}\- ]/, "").tr(" ", "-")}"
        id = base
        id = "#{base}-#{numbers[base] += 1}" while taken.include?(id)
        taken << id

        heading["id"] = id
        heading.add_child(heading.document.create_element("a", "#", class: "anchor", href: "##{id}", "aria-label": "Link to this section"))
      end
    end
end
