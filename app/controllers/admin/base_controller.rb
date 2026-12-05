# Every admin controller inherits this: a guest is sent to sign in, anyone else but an admin is refused.
class Admin::BaseController < ApplicationController
  before_action :require_admin

  private
    def require_admin
      head :forbidden unless Current.user.admin?
    end
end
