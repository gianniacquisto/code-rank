# The whole public dataset, the document at /export.json. Its layout is a
# published contract, see docs/export.md.
class Export
  # Fields are added, never renamed or removed. A breaking change bumps this.
  SCHEMA_VERSION = 1

  # What changes whenever the document does, without building it: counts and the
  # latest change of every table it reads.
  def self.version
    posts = Post.publicly_visible
    authors = posts.select(:author_id)
    relations = [
      posts, User.where(id: authors), Identity.where(user_id: authors),
      PostTechnology.where(post_id: posts.select(:id)), PostTopic.where(post_id: posts.select(:id)),
      Technology.all, TechnologyLink.all, Topic.all
    ]

    [
      SCHEMA_VERSION,
      *relations.map { |relation| [ relation.count, relation.maximum(:updated_at)&.utc&.iso8601(6) ] },
      # A repository GitHub reports unchanged moves only this.
      Technology.maximum(:github_fetched_at)&.utc&.iso8601(6)
    ]
  end

  def initialize(urls:)
    @urls = urls
  end

  def as_json(*)
    # Posts first, and their authors from them, so every author_id has its author.
    posts = Post.publicly_visible.includes(:technologies, :topics).order(:id).to_a
    authors = User.where(id: posts.map(&:author_id)).includes(:identities).order(:id)

    {
      schema_version: SCHEMA_VERSION,
      authors: authors.map { |author| AuthorSerializer.call(author) },
      posts: posts_with_authors(posts, authors).map { |post| PostSerializer.call(post, urls: @urls) },
      technologies: technologies.map { |technology| TechnologySerializer.call(technology, urls: @urls, listed_ids: listed_ids) },
      topics: Topic.includes(:parent).in_tree_order.map { |topic| TopicSerializer.call(topic, urls: @urls) }
    }
  end

  private
    def technologies
      @technologies ||= Technology.listed.includes(links: :to).order(:id).to_a
    end

    def listed_ids
      @listed_ids ||= technologies.map(&:id).to_set
    end

    # The attribution names the author, who is already loaded.
    def posts_with_authors(posts, authors)
      by_id = authors.index_by(&:id)
      posts.each { |post| post.association(:author).target = by_id.fetch(post.author_id) }
    end
end
