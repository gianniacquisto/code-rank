# A problem area a post is about, such as web dev or vector search. Topics nest one
# level: a root and its children.
class Topic < ApplicationRecord
  # Slugs that routes under /topics may take.
  RESERVED_SLUGS = %w[new].freeze
  SEEDS = Rails.root.join("db/topics.yml")

  belongs_to :parent, class_name: "Topic", optional: true, inverse_of: :children
  has_many :children, class_name: "Topic", foreign_key: :parent_id, inverse_of: :parent, dependent: :restrict_with_error
  has_many :post_topics, dependent: :destroy

  scope :in_name_order, -> { order(Arel.sql("lower(topics.name)")) }

  normalizes :name, with: ->(name) { name.squish }

  # The slug is the topic's public address, taken from the name.
  before_validation -> { self.slug = name.to_s.parameterize }, if: -> { name_changed? }

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { case_sensitive: false }
  validates :slug, presence: true, uniqueness: true, exclusion: { in: RESERVED_SLUGS }
  validates :description, length: { maximum: 1000 }
  validate :parent_is_a_root, if: :parent

  # Every root, each followed by its children.
  def self.in_tree_order
    by_parent = in_name_order.to_a.group_by(&:parent_id)
    by_parent.fetch(nil, []).flat_map { |root| [ root, *by_parent.fetch(root.id, []) ] }
  end

  # Inserts the topics in SEEDS that are missing, matched by name, and changes none that exist.
  def self.seed!
    YAML.safe_load_file(SEEDS).each do |entry|
      root = seed_one!(entry)
      entry.fetch("children").each { |child| seed_one!(child, parent: root) }
    end
  end

  def self.seed_one!(entry, parent: nil)
    find_by("lower(name) = lower(?)", entry.fetch("name")) ||
      create!(name: entry.fetch("name"), description: entry.fetch("description"), parent: parent, reviewed: true)
  end
  private_class_method :seed_one!

  # The publicly visible posts about this topic or one of its children, each once.
  def public_posts
    Post.publicly_visible.where(id: PostTopic.where(topic_id: [ id, *child_ids ]).select(:post_id))
  end

  def to_param
    slug
  end

  private
    def parent_is_a_root
      if parent == self || parent.parent_id
        errors.add(:parent, "must be a root topic")
      elsif persisted? && children.exists?
        errors.add(:parent, "cannot be set on a topic that has children")
      end
    end
end
