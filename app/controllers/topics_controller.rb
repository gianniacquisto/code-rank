class TopicsController < ApplicationController
  allow_unauthenticated_access only: :show

  def show
    @topic = Topic.find_by!(slug: params[:slug])
    @children = @topic.children.in_name_order
    posts = @topic.public_posts
    @posts = posts.for_listing
    @technologies = Technology.most_linked_from(posts)
  end
end
