class Technology < ApplicationRecord
  has_many :stars, dependent: :destroy
  has_many :post_technologies, dependent: :destroy

  # The technologies most of +posts+ link, ties by name.
  scope :most_linked_from, ->(posts, limit: 10) {
    joins(:post_technologies).where(post_technologies: { post_id: posts.select(:id) })
      .group(:id).order(Arel.sql("COUNT(*) DESC"), :name).limit(limit)
  }

  validates :name, presence: true, uniqueness: true
  validates :github_url, format: { with: %r{\Ahttps://github\.com/[\w.-]+/[\w.-]+\z}, message: "must be a valid GitHub repository URL" }, allow_blank: true
end
