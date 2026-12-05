class Technology < ApplicationRecord
  has_many :stars, dependent: :destroy
  has_many :post_technologies, dependent: :destroy
  validates :name, presence: true, uniqueness: true
  validates :github_url, format: { with: %r{\Ahttps://github\.com/[\w.-]+/[\w.-]+\z}, message: "must be a valid GitHub repository URL" }, allow_blank: true
end
