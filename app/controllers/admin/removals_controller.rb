# Removing a post (create) and restoring it (destroy).
class Admin::RemovalsController < Admin::BaseController
  before_action :set_post

  def show
  end

  def create
    if @post.remove(by: Current.user, reason: params[:reason])
      redirect_to admin_post_removal_path(@post), notice: "Post removed."
    else
      render :show, status: :unprocessable_entity
    end
  end

  def destroy
    if @post.restore(by: Current.user, reason: params[:reason])
      redirect_to admin_post_removal_path(@post), notice: "Post restored.", status: :see_other
    else
      render :show, status: :unprocessable_entity
    end
  end

  private
    def set_post
      @post = Post.find_by!(slug: params[:post_slug])
    end
end
