# What a practitioner writes about something they built: markdown in a text column.
class Post < ApplicationRecord
  include Moderatable
  include Searchable

  # What a new post is licensed under, and what the author agrees to on publishing.
  LICENSE = "CC-BY-4.0"
  # Every value posts.license can hold, as the pages name and link it.
  LICENSES = { LICENSE => { name: "CC BY 4.0", url: "https://creativecommons.org/licenses/by/4.0/" } }.freeze
  NEW_ACCOUNT_PUBLISH_LIMIT = 3
  # Slugs that routes under /posts already take.
  RESERVED_SLUGS = %w[new preview].freeze

  belongs_to :author, class_name: "User", inverse_of: :posts
  has_many :post_technologies, dependent: :destroy
  has_many :technologies, through: :post_technologies
  has_many :post_topics, dependent: :destroy
  has_many :topics, through: :post_topics

  enum :status, { draft: "draft", published: "published", removed: "removed" }

  normalizes :title, :summary, with: ->(text) { text.squish }

  # What everyone may see: the one rule for pages, the sitemap and later listings, MCP and export.
  # publicly_visible? is the same rule for a single post.
  scope :publicly_visible, -> { published.where(author_id: User.where(suspended_at: nil)) }

  # As a list of posts shows them, newest first publish first, without the bodies.
  scope :for_listing, -> { select(:id, :author_id, :slug, :title, :summary, :published_at).includes(:author, :technologies).order(published_at: :desc, id: :desc) }

  validates :title, presence: true, length: { maximum: 200 }
  validates :summary, length: { maximum: 1000 }
  validates :body, length: { maximum: 100_000 }
  validates :body, presence: true, if: :published?

  # The slug follows the title until the first publish. From then on it is the post's public address.
  before_save :assign_slug, if: -> { slug.blank? || (title_changed? && published_at.nil?) }

  def to_param
    slug
  end

  # How a copy of the post credits it, as CC BY asks. +url+ is the post's address.
  def attribution(url:)
    terms = LICENSES.fetch(license)
    %("#{title}" by #{author.display_name}, #{url}, licensed under #{terms[:name]} (#{terms[:url]}))
  end

  # Publishes a draft. Answers false, with the reason in errors, when it cannot.
  def publish
    with_lock do
      if published?
        true
      elsif removed?
        errors.add(:base, "This post was removed.")
        false
      elsif publish_limit_reached?
        errors.add(:base, "New accounts can publish #{NEW_ACCOUNT_PUBLISH_LIMIT} posts in 24 hours. Try again later.")
        false
      else
        update(status: :published, published_at: published_at || Time.current)
      end
    end
  end

  # Only an admin's step, as is restore. published_at stays.
  def remove(by:, reason:)
    moderate("remove_post", by: by, reason: reason, refusal: -> { "Only a published post can be removed." unless published? }) do
      update(status: :removed)
    end
  end

  def restore(by:, reason: nil)
    moderate("restore_post", by: by, reason: reason, refusal: -> { "Only a removed post can be restored." unless removed? }) do
      update(status: :published)
    end
  end

  def publicly_visible?
    published? && !author.suspended?
  end

  def visible_to?(user)
    publicly_visible? || !!user&.admin? || (draft? && authored_by?(user))
  end

  def editable_by?(user)
    !!user&.admin? || (!removed? && authored_by?(user))
  end

  def authored_by?(user)
    !!user && user.id == author_id
  end

  private
    # Counts every first publish in the window, whatever became of the post.
    def publish_limit_reached?
      author.new_account? && author.posts.where(published_at: 24.hours.ago..).count >= NEW_ACCOUNT_PUBLISH_LIMIT
    end

    # Runs inside the save's transaction, which on SQLite holds the write lock.
    def assign_slug
      base = title.parameterize.first(80).delete_suffix("-").presence || "post"
      candidate = base
      number = 1
      candidate = "#{base}-#{number += 1}" while RESERVED_SLUGS.include?(candidate) || Post.where.not(id: id).exists?(slug: candidate)
      self.slug = candidate
    end
end
