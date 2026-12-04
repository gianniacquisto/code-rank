# A signed-in browser. It expires after LIFETIME without use, counted from
# updated_at, which the Authentication concern moves at most once per REFRESH_AFTER.
class Session < ApplicationRecord
  LIFETIME = 30.days
  REFRESH_AFTER = 1.day

  belongs_to :user

  scope :active, -> { where(updated_at: LIFETIME.ago..) }

  def expired?
    updated_at < LIFETIME.ago
  end

  def due_for_refresh?
    updated_at < REFRESH_AFTER.ago
  end
end
