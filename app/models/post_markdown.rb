# A post body as HTML: CommonMark/GFM with raw HTML left out, sanitized, then
# given what the post page needs. The markdown stays the source of truth.
#
# [[technology:Name]] and [[topic:Name]] link the page of what they name. They are
# looked up here, on each render, so a name nothing has stays as it was written.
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
  BLOCKS = %w[blockquote h1 h2 h3 h4 h5 h6 hr ol p pre section table ul].freeze
  LINK_REL = "nofollow ugc"
  WIKILINK = /\[\[(technology|topic):([^\[\]\r\n]{1,200})\]\]/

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

  # The ids of what the body links.
  def technology_ids
    linked_ids("technology")
  end

  def topic_ids
    linked_ids("topic")
  end

  # The names the body links as technologies that none has, each once, in body order.
  def unknown_technology_names
    document
    @written.filter_map { |kind, name| name.strip.presence if kind == "technology" && !@targets.key?([ kind, name ]) }.uniq(&:downcase)
  end

  private
    def linked_ids(kind)
      document
      @targets.filter_map { |(target_kind, _), (id, _)| id if target_kind == kind }.uniq
    end

    def document
      # Held in one element: searching a bare fragment takes the square of its top-level nodes.
      @document ||= Nokogiri::HTML5.fragment("<div>#{sanitized_html}</div>", max_tree_depth: -1).child.tap do |fragment|
        contain_images(fragment)
        mark_diagrams(fragment)
        # Before the site's own links go in: those carry no rel.
        fragment.css("a").each { |link| link["rel"] = LINK_REL }
        link_wikilinks(fragment)
        name_task_boxes(fragment)
        # Before the anchors, whose "#" is no part of what a box or a block says.
        contain_wide_blocks(fragment)
        anchor_headings(fragment)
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

    # In text only, and not where it is code or already a link.
    def link_wikilinks(fragment)
      texts = fragment.xpath(".//text()[contains(., '[[')][not(ancestor::code or ancestor::pre or ancestor::a)]")
      @written = texts.flat_map { |text| text.text.scan(WIKILINK) }.uniq
      @targets = look_up(@written)
      return if @targets.empty?

      texts.each do |text|
        # Split around the links: text, kind, name, text, kind, name, ..., text.
        parts = text.text.split(WIKILINK, -1)
        next if parts.size == 1

        html = parts.each_slice(3).map do |before, kind, name|
          "#{ERB::Util.html_escape(before)}#{wikilink(kind, name) if kind}"
        end
        text.replace(html.join)
      end
    end

    def wikilink(kind, name)
      _, path = @targets[[ kind, name ]]
      return ERB::Util.html_escape("[[#{kind}:#{name}]]") unless path

      %(<a class="wikilink" href="#{ERB::Util.html_escape(path)}">#{ERB::Util.html_escape(name.strip)}</a>)
    end

    # [kind, name as written] => [id, path], with one query for each kind written.
    def look_up(written)
      written.group_by(&:first).each_with_object({}) do |(kind, links), targets|
        by_name, by_name_slug = index_by_name(kind)
        links.each do |link|
          key = link.last.strip.downcase
          id, slug = by_name[key] || by_name_slug[key]
          targets[link] = [ id, path_to(kind, id, slug) ] if id
        end
      end
    end

    # Every row, by its name and by the slug its name now gives. Not by the slug column:
    # a technology keeps its first slug, and a link to a name it no longer has is not one.
    # All of them, because SQLite folds the case of Latin letters only.
    def index_by_name(kind)
      model = kind == "technology" ? Technology : Topic
      by_name = {}
      by_name_slug = {}
      model.order(:id).pluck(:id, :name, :slug).each do |id, name, slug|
        by_name[name.to_s.downcase] ||= [ id, slug ]
        by_name_slug[name.to_s.parameterize] ||= [ id, slug ]
      end
      [ by_name, by_name_slug.except("") ]
    end

    def path_to(kind, id, slug)
      routes = Rails.application.routes.url_helpers
      kind == "technology" ? routes.technology_path(Technology.param_for(id, slug)) : routes.topic_path(slug)
    end

    # A task list's checkbox has no label of its own: it is named by the text that follows
    # it, up to the next block, so that nested items are not part of the name.
    def name_task_boxes(fragment)
      fragment.css("input[type=checkbox]").each do |box|
        node = box.next_sibling
        # In a loose list the text is a paragraph behind the box.
        node = node.next_sibling while node&.text? && node.text.blank?
        if node&.name == "p"
          text = node.text
        else
          text = +""
          while node && !BLOCKS.include?(node.name)
            text << node.text
            node = node.next_sibling
          end
        end
        box["aria-label"] = text.squish.truncate(200).presence || "Task"
      end
    end

    # Code and tables too wide for the page scroll in their own box, which the keyboard
    # has to be able to reach to scroll it.
    def contain_wide_blocks(fragment)
      fragment.css("pre:not(.mermaid)").each { |block| block["tabindex"] = "0" }
      fragment.css("table").each do |table|
        box = table.document.create_element("div", class: "post-table", tabindex: "0")
        table.replace(box)
        box.add_child(table)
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
        heading.add_child(heading.document.create_element("a", "#", class: "anchor", href: "##{id}", rel: LINK_REL, "aria-label": "Link to this section"))
      end
    end
end
