# What an admin did, to what and why. Append-only, and the only home of the reason.
class ModerationEvent < ApplicationRecord
  ACTIONS = %w[remove_post restore_post suspend_user unsuspend_user].freeze
  REASON_REQUIRED = %w[remove_post suspend_user].freeze

  belongs_to :actor, class_name: "User", inverse_of: :moderation_actions
  belongs_to :target, polymorphic: true

  normalizes :reason, with: ->(text) { text.strip.presence }

  validates :action, inclusion: { in: ACTIONS }
  validates :reason, presence: true, if: -> { action.in?(REASON_REQUIRED) }
  validates :reason, length: { maximum: 1000 }

  def readonly?
    persisted?
  end
end
