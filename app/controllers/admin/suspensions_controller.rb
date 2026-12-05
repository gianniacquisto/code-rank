# Suspending a user (create) and unsuspending them (destroy).
class Admin::SuspensionsController < Admin::BaseController
  before_action :set_user

  def show
  end

  def create
    if @user.suspend(by: Current.user, reason: params[:reason])
      redirect_to admin_user_suspension_path(@user), notice: "User suspended."
    else
      render :show, status: :unprocessable_entity
    end
  end

  def destroy
    if @user.unsuspend(by: Current.user, reason: params[:reason])
      redirect_to admin_user_suspension_path(@user), notice: "User unsuspended.", status: :see_other
    else
      render :show, status: :unprocessable_entity
    end
  end

  private
    def set_user
      @user = User.find(params[:user_id])
    end
end
