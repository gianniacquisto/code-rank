# The admin page: what is new, and who is suspended.
class Admin::DashboardController < Admin::BaseController
  RECENT = 50

  def show
    # Drafts were never public, so there is nothing to moderate in them.
    @posts = Post.where.not(status: :draft).includes(:author).order(published_at: :desc, id: :desc).limit(RECENT)
    @signups = User.order(created_at: :desc, id: :desc).limit(RECENT)
    @suspended = User.where.not(suspended_at: nil).order(suspended_at: :desc)
  end
end
