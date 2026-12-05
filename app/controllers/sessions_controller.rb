class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create failure ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_url, alert: "Try again later." }

  def new
  end

  # The GitHub callback. OmniAuth has verified it before the request gets here.
  def create
    user = User.from_omniauth(request.env["omniauth.auth"])
    # Locked, so that a suspension cannot land between the check and the new session.
    user.with_lock { start_new_session_for(user) unless user.suspended? }

    if user.suspended?
      redirect_to new_session_path, alert: "This account is suspended."
    else
      redirect_to after_authentication_url
    end
  end

  def failure
    redirect_to new_session_path, alert: "GitHub sign-in did not complete. Try again."
  end

  def destroy
    terminate_session
    redirect_to technologies_path
  end
end
