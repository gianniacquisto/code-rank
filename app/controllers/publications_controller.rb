# The publish step of a draft: its author's alone, and the first time with the license agreement.
class PublicationsController < ApplicationController
  include PostScoped

  before_action -> { set_post params[:post_slug] }
  before_action :require_author
  before_action :require_draft

  def new
  end

  def create
    if !Current.user.accepted_license? && params[:accept_license] != "1"
      @post.errors.add(:base, "Agree to the license to publish.")
    elsif publish
      return redirect_to @post, notice: "Published."
    end
    render :new, status: :unprocessable_entity
  end

  private
    def require_author
      head :forbidden unless @post.authored_by?(Current.user)
    end

    def require_draft
      redirect_to @post unless @post.draft?
    end

    def publish
      Post.transaction do
        published = @post.publish
        Current.user.accept_license!(@post.license) if published
        published
      end
    end
end
