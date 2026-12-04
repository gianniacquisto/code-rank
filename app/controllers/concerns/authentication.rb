module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  def authenticate_user!
    require_authentication
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def find_session_by_cookie
      return unless cookies.signed[:session_id]
      return unless record = Session.find_by(id: cookies.signed[:session_id])

      if record.expired?
        record.destroy
        cookies.delete(:session_id)
        nil
      else
        refresh_session(record) if record.due_for_refresh?
        record
      end
    end

    # Slides the expiry of a session in use: the row and the cookie together.
    def refresh_session(record)
      record.touch
      set_session_cookie(record)
    end

    def set_session_cookie(record)
      cookies.signed[:session_id] = { value: record.id, expires: Session::LIFETIME, httponly: true, same_site: :lax }
    end

    def request_authentication
      # Only a page can be returned to: sign-in comes back with a GET.
      session[:return_to_after_authenticating] = request.url if request.get? || request.head?
      redirect_to new_session_path
    end

    def after_authentication_url
      session.delete(:return_to_after_authenticating) || root_url
    end

    def start_new_session_for(user)
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
        Current.session = session
        set_session_cookie(session)
      end
    end

    def terminate_session
      Current.session.destroy
      cookies.delete(:session_id)
    end
end
