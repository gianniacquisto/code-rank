# A post as the MCP tools answer it, see docs/mcp.md: what the export says of it
# (PostSerializer), with its author, technologies and topics named in place.
class PostResultSerializer
  # What a list of posts shows, without the body.
  def self.call(post, urls:)
    present(post, PostSerializer.call(post, urls: urls))
  end

  # The whole post.
  def self.full(post, urls:)
    export = PostSerializer.call(post, urls: urls)
    present(post, export).merge(
      body_markdown: export[:body],
      license: { id: export[:license], name: Post::LICENSES.fetch(post.license).fetch(:name), url: export[:license_url] },
      attribution: export[:attribution],
      updated_at: export[:updated_at]
    )
  end

  def self.present(post, export)
    author = AuthorSerializer.call(post.author)
    {
      **export.slice(:title, :slug, :url, :summary),
      author: { name: author[:name], url: author[:accounts].first&.fetch(:url) },
      technologies: named(post.technologies),
      topics: named(post.topics),
      published_at: export[:published_at]
    }
  end

  def self.named(records)
    records.sort_by(&:to_param).map { |record| { slug: record.to_param, name: record.name } }
  end
  private_class_method :present, :named
end
