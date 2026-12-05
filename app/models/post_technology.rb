class PostTechnology < ApplicationRecord
  belongs_to :post
  belongs_to :technology
end
