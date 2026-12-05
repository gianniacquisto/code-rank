# A record admins act on. Each action changes the record and logs a ModerationEvent, both or neither.
module Moderatable
  extend ActiveSupport::Concern

  included do
    has_many :moderation_events, as: :target
  end

  private
    # Answers false, with the reason in errors, when +refusal+ names why not or
    # the event or the change does not validate.
    def moderate(action, by:, reason:, refusal:)
      with_lock do
        if (why = refusal.call)
          errors.add(:base, why)
          next false
        end

        # Not built through the association, whose records saving self would save too.
        event = ModerationEvent.new(target: self, actor: by, action: action, reason: reason)
        unless event.valid?
          event.errors.each { |error| errors.add(:base, error.full_message) }
          next false
        end

        unless yield
          # What did not save must not show as done. The errors stay.
          restore_attributes
          raise ActiveRecord::Rollback
        end
        event.save!
      end || false
    end
end
