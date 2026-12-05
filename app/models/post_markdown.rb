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

  def initialize(source)
    @source = source.to_s
  end

  def to_html
    document.to_html.html_safe
  end

  def diagram?
    document.at_css("pre.mermaid").present?
  end

  private
    def document
      @document ||= Nokogiri::HTML5.fragment(sanitized_html, max_tree_depth: -1).tap do |fragment|
        contain_images(fragment)
        mark_diagrams(fragment)
        anchor_headings(fragment)
        fragment.css("a").each { |link| link["rel"] = LINK_REL }
      end
    end

    def sanitized_html
      # No syntax highlighter: it styles inline, which the Content Security Policy blocks.
      html = Commonmarker.to_html(@source, options: OPTIONS, plugins: { syntax_highlighter: nil })
      Rails::HTML5::SafeListSanitizer.new.sanitize(html, tags: TAGS, attributes: ATTRIBUTES)
    rescue Commonmarker::NestingDepthExceededError
      ERB::Util.html_escape(@source).then { |source| "<pre>#{source}</pre>" }
    end

    # Only images served by this site are shown. Any other becomes a link to it,
    # or its text where it already is inside a link or has no linkable address.
    def contain_images(fragment)
      fragment.css("img").each do |image|
        source = image["src"].to_s
        next if source.match?(%r{\A/(?![/\\])})

        text = image["alt"].presence || source
        if source.match?(%r{\A(https?:)?//}i) && image.ancestors("a").empty?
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
      fragment.css("h1, h2, h3, h4, h5, h6").each do |heading|
        base = "h-#{heading.text.strip.downcase.gsub(/[^\p{Word}\- ]/, "").tr(" ", "-")}"
        id = base
        number = 0
        id = "#{base}-#{number += 1}" while taken.include?(id)
        taken << id

        heading["id"] = id
        heading.add_child(heading.document.create_element("a", "#", class: "anchor", href: "##{id}", "aria-label": "Link to this section"))
      end
    end
end
