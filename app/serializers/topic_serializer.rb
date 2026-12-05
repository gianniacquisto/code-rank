# A topic, naming its parent by slug, see docs/export.md.
class TopicSerializer
  def self.call(topic, urls:)
    {
      slug: topic.slug,
      url: urls.topic_url(topic),
      name: topic.name,
      description: topic.description,
      reviewed: topic.reviewed,
      parent: topic.parent&.slug,
      created_at: topic.created_at.utc.iso8601(6),
      updated_at: topic.updated_at.utc.iso8601(6)
    }
  end
end
