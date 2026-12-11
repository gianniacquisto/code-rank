# One piece of software, see docs/technologies.md and ADR 0003.
class Technology < ApplicationRecord
  # Kept in the database until production has backups (COD-71). github_repo replaces it.
  self.ignored_columns = %w[github_url]

  # Written only by GithubSyncJob. Here they are only cleared, when the repository changes.
  FETCHED_COLUMNS = %w[github_stars github_description github_archived github_pushed_at github_license github_language github_etag github_fetched_at].freeze
  # What saving one post may create, see docs/technologies.md.
  NEW_PER_SAVE = 3
  NEW_NAME_LIMIT = 60
  # owner/repository, where neither part is a path step.
  GITHUB_REPO = %r{\A(?!\.\.?/)[\w.-]+/(?!\.\.?\z)[\w.-]+\z}

  has_many :post_technologies, dependent: :destroy
  has_many :links, class_name: "TechnologyLink", foreign_key: :from_id, inverse_of: :from, dependent: :destroy
  has_many :inbound_links, class_name: "TechnologyLink", foreign_key: :to_id, inverse_of: :to, dependent: :destroy

  # The technologies most of +posts+ link, ties by name.
  scope :most_linked_from, ->(posts, limit: 10) {
    joins(:post_technologies).where(post_technologies: { post_id: posts.select(:id) })
      .group(:id).order(Arel.sql("COUNT(*) DESC"), :name).limit(limit)
  }

  # What everyone may see, on every public surface: reviewed, or linked by a publicly visible post.
  # Anyone signed in can create a technology, so its name is not public before one of the two.
  scope :listed, -> { where(reviewed: true).or(where(id: PostTechnology.where(post_id: Post.publicly_visible.select(:id)).select(:technology_id))) }

  # What +user+ (nil for a visitor) may see: the listed ones, those a post of theirs that is not
  # removed links, and all of them for an admin.
  scope :visible_to, ->(user) {
    next all if user&.admin?
    next listed unless user

    listed.or(where(id: PostTechnology.where(post_id: user.posts.where.not(status: :removed).select(:id)).select(:technology_id)))
  }

  # What the form of +post+ may offer, and what a request may pick for it, for +user+: what they
  # may see, and what the post has joined in the database.
  scope :choosable, ->(user, post) { visible_to(user).or(where(id: PostTechnology.where(post_id: post.id).select(:technology_id))) }

  normalizes :description, :github_repo, :homepage_url, with: ->(value) { value.strip.presence }

  validates :name, presence: true, uniqueness: { case_sensitive: false }
  validates :slug, uniqueness: true, allow_nil: true
  validates :github_repo, format: { with: GITHUB_REPO, message: "must be owner/repository" },
    uniqueness: { case_sensitive: false }, allow_nil: true
  validate :homepage_url_is_https, if: :homepage_url

  # The slug is the technology's identity: taken from the first name, and kept.
  before_validation :assign_slug, if: -> { slug.blank? && name.to_s.parameterize.present? }
  after_create -> { update_column(:slug, free_slug("technology-#{id}")) }, if: -> { slug.blank? }
  before_update -> { FETCHED_COLUMNS.each { |column| self[column] = nil } }, if: :github_repo_changed?
  after_commit -> { GithubSyncJob.perform_later(self) }, on: %i[ create update ],
    if: -> { saved_change_to_github_repo? && github_repo }

  # Creates, unreviewed, those of +linked+ (names a post links that no technology has)
  # that are among +chosen+, whatever their case.
  def self.create_chosen(linked, chosen:)
    chosen = chosen.map { |name| name.to_s.strip.downcase }.to_set
    names = linked.select { |name| name.length <= NEW_NAME_LIMIT && chosen.include?(name.downcase) }
    names.first(NEW_PER_SAVE).map { |name| create!(name: name) }
  end

  # How many publicly visible posts link each technology, by id. None means no entry.
  def self.public_post_counts
    PostTechnology.where(post_id: Post.publicly_visible.select(:id)).group(:technology_id).count
  end

  # A row without a slug (written by the release before slugs, while it was being
  # replaced) is addressed by its id.
  def self.find_by_param!(param)
    find_by(slug: param) || find_by!(slug: nil, id: param[/\Atechnology-(\d+)\z/, 1])
  end

  # The address of a row, see find_by_param!.
  def self.param_for(id, slug)
    slug.presence || id && "technology-#{id}"
  end

  # visible_to for a single technology.
  def visible_to?(user)
    self.class.visible_to(user).exists?(id)
  end

  def to_param
    self.class.param_for(id, slug)
  end

  # The publicly visible posts that link this technology.
  def public_posts
    Post.publicly_visible.where(id: post_technologies.select(:post_id))
  end

  def github_url
    "https://github.com/#{github_repo}" if github_repo
  end

  private
    def assign_slug
      self.slug = free_slug(name.parameterize.first(80).delete_suffix("-"))
    end

    # +base+, numbered from 2 when another technology has it.
    def free_slug(base)
      candidate = base
      number = 1
      candidate = "#{base}-#{number += 1}" while Technology.where.not(id: id).exists?(slug: candidate)
      candidate
    end

    def homepage_url_is_https
      uri = URI.parse(homepage_url)
      errors.add(:homepage_url, "must be an https URL") unless uri.is_a?(URI::HTTPS) && uri.host.present?
    rescue URI::InvalidURIError
      errors.add(:homepage_url, "must be an https URL")
    end
end
