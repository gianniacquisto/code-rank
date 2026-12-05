# How one technology relates to another: "Neon is based on PostgreSQL".
class TechnologyLink < ApplicationRecord
  # Every kind, as a page words it between the two names.
  VERBS = { "based_on" => "is based on", "extends" => "extends" }.freeze

  belongs_to :from, class_name: "Technology", inverse_of: :links
  belongs_to :to, class_name: "Technology", inverse_of: :inbound_links

  validates :kind, inclusion: { in: VERBS.keys }, uniqueness: { scope: %i[ from_id to_id ] }
  validate -> { errors.add(:to, "must be another technology") if from == to }

  def verb
    VERBS.fetch(kind)
  end
end
