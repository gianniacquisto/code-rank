# An account at an external sign-in provider, and the only home of provider and uid.
class Identity < ApplicationRecord
  belongs_to :user
end
