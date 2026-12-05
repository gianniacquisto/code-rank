class HomeController < ApplicationController
  allow_unauthenticated_access only: :show

  LATEST_POSTS = 10

  def show
    @posts = Post.publicly_visible.for_listing.limit(LATEST_POSTS)
    @topics = Topic.where(parent_id: nil).in_name_order
  end
end
