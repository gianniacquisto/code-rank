# Whether bytes are an SVG the site will serve: :safe, :unsafe (an SVG that is
# refused, never cleaned) or :not_svg. It errs towards refusing. The headers uploads
# are served with are the second wall, see UploadsController.
class SvgCheck
  SVG_NAMESPACE = "http://www.w3.org/2000/svg"
  # A browser runs and renders HTML elements inside an SVG document.
  HTML_NAMESPACE = "http://www.w3.org/1999/xhtml"
  BANNED_ELEMENTS = %w[script foreignobject].freeze
  # DTD declarations define entities and default attributes, which put into the
  # document what the checks below do not see. A doctype without them is fine.
  DTD_DECLARATION = /<!(?:ENTITY|ATTLIST|ELEMENT|NOTATION)/
  DECLARED_ENCODING = /\A<\?xml\s[^>]*?encoding\s*=\s*["']([^"']*)["']/
  # What an animation may not write to: links and event handlers. A namespace prefix
  # is any XML name, not only ASCII, so whatever stands before a colon counts as one.
  ANIMATED_TARGET = /\A(?:[^:]*:)?\s*(?:href\s*\z|on)/i

  def self.call(bytes)
    new(bytes).call
  end

  def initialize(bytes)
    @text = bytes.dup.force_encoding(Encoding::UTF_8)
  end

  def call
    # The text checks and the parser must read the same characters, so UTF-8 only.
    return :not_svg unless @text.valid_encoding? && !@text.include?("\0")

    @text = @text.delete_prefix("﻿")
    return :not_svg unless @text.lstrip.start_with?("<")
    # Before parsing, so no entity is ever defined in the parser.
    return :unsafe if @text.match?(DTD_DECLARATION) || foreign_encoding?

    document = Nokogiri::XML::Document.parse(@text, nil, "UTF-8", Nokogiri::XML::ParseOptions.new.strict.nonet.to_i)
    return :not_svg unless svg_root?(document.root)

    safe?(document) ? :safe : :unsafe
  rescue Nokogiri::XML::SyntaxError
    :not_svg
  end

  private
    def foreign_encoding?
      declared = @text[DECLARED_ENCODING, 1]
      declared.present? && !declared.casecmp?("UTF-8") && !declared.casecmp?("US-ASCII")
    end

    def svg_root?(root)
      root&.name == "svg" && root.namespace&.href == SVG_NAMESPACE
    end

    def safe?(document)
      # Errors the parser got past, such as an undeclared prefix.
      return false if document.errors.any?

      each_node(document) do |node|
        # xml-stylesheet can load CSS or XSLT from anywhere.
        return false if node.processing_instruction?
        return false if node.element? && (banned_element?(node) || node.attribute_nodes.any? { |attribute| banned_attribute?(attribute) })
      end
      true
    end

    # Walked node by node: an XPath or a node set over hundreds of thousands of
    # nodes takes quadratic time, and a 2 MB file can hold that many.
    def each_node(document)
      pending = [ document.child ].compact
      while (node = pending.pop)
        yield node
        pending.push(*[ node.next_sibling, (node.child if node.element?) ].compact)
      end
    end

    def banned_element?(element)
      BANNED_ELEMENTS.include?(element.name.downcase) || element.namespace&.href == HTML_NAMESPACE
    end

    # Attribute names come without their prefix, so xlink:href is "href" here.
    def banned_attribute?(attribute)
      name = attribute.name.downcase
      name.start_with?("on") ||
        (name == "href" && !attribute.value.strip.start_with?("#")) ||
        (name == "base" && attribute.namespace&.prefix == "xml") ||
        (name == "attributename" && attribute.value.match?(ANIMATED_TARGET))
    end
end
