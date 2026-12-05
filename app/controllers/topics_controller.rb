class TopicsController < ApplicationController
  allow_unauthenticated_access only: :show

  def show
    @topic = Topic.find_by!(slug: params[:slug])
    @children = @topic.children.in_name_order
    posts = @topic.public_posts
    # Without the bodies, which the list does not show.
    @posts = posts.select(:id, :author_id, :slug, :title, :summary, :published_at)
      .includes(:author).order(published_at: :desc, id: :desc)
    @technologies = Technology.most_linked_from(posts)
  end
end
