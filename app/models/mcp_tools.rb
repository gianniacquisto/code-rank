# The tools of the MCP server. Names, inputs and outputs are a published
# contract, see docs/mcp.md: add fields, never rename or remove them, and give a
# breaking change a new tool name.
class McpTools
  class InvalidArguments < StandardError; end
  class NotFound < StandardError; end

  DEFAULT_LIMIT = 10
  MAX_LIMIT = 25
  MAX_QUERY = 200
  # get_technology carries this many of a technology's posts.
  TECHNOLOGY_POSTS = 25

  def self.definition(name, description, properties: {}, required: [])
    {
      name: name,
      description: description,
      inputSchema: { type: "object", properties: properties, required: required, additionalProperties: false },
      annotations: { readOnlyHint: true }
    }
  end
  private_class_method :definition

  DEFINITIONS = [
    definition("search_posts",
      "Search the posts practitioners wrote on Code Rank about technology choices. Every word of the query must match " \
      "the title, summary or body. Answers each post without its body: read one with get_post, and cite its url.",
      properties: {
        query: { type: "string", minLength: 1, maxLength: MAX_QUERY, description: "Words to find. All must match, so use few." },
        topic: { type: "string", description: "A topic slug from list_topics. Includes its child topics." },
        technology: { type: "string", description: "A technology slug, such as postgresql." },
        limit: { type: "integer", minimum: 1, maximum: MAX_LIMIT, default: DEFAULT_LIMIT, description: "At most this many posts." }
      },
      required: %w[query]),
    definition("get_post",
      "Read one post: its markdown body, metadata, license and attribution line. Cite its url when you use it.",
      properties: { slug: { type: "string", description: "A post slug, as search_posts and get_technology give it." } },
      required: %w[slug]),
    definition("list_topics", "List the topics posts are about, as a tree with post counts."),
    definition("get_technology",
      "Look up one technology: its description, where it is hosted with GitHub's stars and when they were fetched, " \
      "the technologies it builds on or extends, and its newest posts. Cite the url of what you use.",
      properties: { name: { type: "string", description: "A technology slug or name, such as postgresql." } },
      required: %w[name])
  ].freeze

  def initialize(urls:)
    @urls = urls
  end

  # The structured output of tool +name+.
  def call(name, arguments)
    definition = DEFINITIONS.find { |tool| tool[:name] == name } or raise InvalidArguments, "Unknown tool."
    send(definition[:name], **checked(definition[:inputSchema], arguments))
  end

  private
    def search_posts(query:, topic: nil, technology: nil, limit: DEFAULT_LIMIT)
      posts = topic ? find_topic(topic).public_posts : Post.publicly_visible
      posts = posts.where(id: find_technology(technology).post_technologies.select(:post_id)) if technology

      { posts: results(posts.search(query).limit(limit)) }
    end

    def get_post(slug:)
      post = with_what_it_names(Post.publicly_visible).find_by(slug: slug) or raise NotFound, "Post not found."

      PostResultSerializer.full(post, urls: @urls)
    end

    def list_topics
      # Which public posts each topic has, in one read.
      posts = PostTopic.where(post_id: Post.publicly_visible.select(:id)).pluck(:topic_id, :post_id)
        .group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
      children = Topic.in_tree_order.group_by(&:parent_id)

      { topics: children.fetch(nil, []).map { |root| topic_tree(root, children.fetch(root.id, []), posts) } }
    end

    # A root with its children. It counts a post once, whether the post names it, its children or both.
    def topic_tree(root, children, posts)
      own = [ root, *children ].flat_map { |topic| posts.fetch(topic.id, []) }.uniq
      topic_entry(root, own.size).merge(
        children: children.map { |child| topic_entry(child, posts.fetch(child.id, []).size) })
    end

    def topic_entry(topic, post_count)
      { slug: topic.slug, name: topic.name, url: @urls.topic_url(topic), description: topic.description, post_count: post_count }
    end

    def get_technology(name:)
      technology = find_technology(name)
      posts = technology.public_posts

      listed_ids = Technology.listed.where(id: technology.links.map(&:to_id)).ids.to_set

      TechnologySerializer.call(technology, urls: @urls, listed_ids: listed_ids)
        .slice(:slug, :url, :name, :reviewed, :description, :homepage_url, :sources, :links)
        .merge(post_count: posts.count, posts: results(posts.order(published_at: :desc, id: :desc).limit(TECHNOLOGY_POSTS)))
    end

    def results(posts)
      with_what_it_names(posts).map { |post| PostResultSerializer.call(post, urls: @urls) }
    end

    def with_what_it_names(posts)
      posts.includes(:technologies, :topics, author: :identities)
    end

    # A slug, or a name that parameterizes to one.
    def find_topic(name)
      Topic.find_by(slug: name) || Topic.find_by(slug: name.parameterize) or raise NotFound, "Topic not found."
    end

    def find_technology(name)
      technology_at(name) || technology_at(name.parameterize) or raise NotFound, "Technology not found."
    end

    # One that is not listed reads as one that never was.
    def technology_at(param)
      Technology.listed.find_by_param!(param)
    rescue ActiveRecord::RecordNotFound
      nil
    end

    # The arguments as keywords, once they are what the input schema says. A null is an argument left out.
    def checked(schema, arguments)
      arguments = {} if arguments.nil?
      raise InvalidArguments, "arguments must be an object." unless arguments.is_a?(Hash)

      arguments = arguments.compact.symbolize_keys
      unknown = arguments.keys - schema[:properties].keys
      raise InvalidArguments, "Unknown argument: #{unknown.join(", ")}." if unknown.any?

      missing = schema[:required].map(&:to_sym) - arguments.keys
      raise InvalidArguments, "Missing argument: #{missing.join(", ")}." if missing.any?

      arguments.each { |argument, value| check(argument, value, schema[:properties].fetch(argument)) }
    end

    def check(argument, value, property)
      case property[:type]
      when "string"
        raise InvalidArguments, "#{argument} must be a string." unless value.is_a?(String) && value.valid_encoding?
        raise InvalidArguments, "#{argument} must not be empty." if value.blank?
        raise InvalidArguments, "#{argument} must be at most #{property[:maxLength]} characters." if property[:maxLength] && value.length > property[:maxLength]
      when "integer"
        unless value.is_a?(Integer) && value.between?(property[:minimum], property[:maximum])
          raise InvalidArguments, "#{argument} must be an integer from #{property[:minimum]} to #{property[:maximum]}."
        end
      end
    end
end
