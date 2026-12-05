# Finds the post a request is about. One the visitor may not see does not exist for them.
module PostScoped
  extend ActiveSupport::Concern

  private
    def set_post(slug)
      authenticated?
      @post = Post.find_by!(slug: slug)
      raise ActiveRecord::RecordNotFound unless @post.visible_to?(Current.user)
    end
end
