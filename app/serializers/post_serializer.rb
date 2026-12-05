# A post as machine readers get it, see docs/export.md. +urls+ answers the route
# helpers, so addresses name the host of the request (ADR 0004).
class PostSerializer
  def self.call(post, urls:)
    url = urls.post_url(post)
    {
      slug: post.slug,
      url: url,
      title: post.title,
      summary: post.summary,
      body: post.body,
      author_id: post.author_id,
      license: post.license,
      license_url: Post::LICENSES.fetch(post.license).fetch(:url),
      attribution: post.attribution(url: url),
      technologies: post.technologies.map(&:to_param).sort,
      topics: post.topics.map(&:to_param).sort,
      published_at: post.published_at&.utc&.iso8601(6),
      created_at: post.created_at.utc.iso8601(6),
      updated_at: post.updated_at.utc.iso8601(6)
    }
  end
end
