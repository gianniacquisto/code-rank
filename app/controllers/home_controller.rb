class HomeController < ApplicationController
  allow_unauthenticated_access only: :show

  LATEST_POSTS = 10

  def show
    @posts = Post.publicly_visible.for_listing.limit(LATEST_POSTS)
    @topics = Topic.in_tree_order
  end
end
