class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create failure ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_url, alert: "Try again later." }

  def new
  end

  # The GitHub callback. OmniAuth has verified it before the request gets here.
  def create
    start_new_session_for User.from_omniauth(request.env["omniauth.auth"])
    redirect_to after_authentication_url
  end

  def failure
    redirect_to new_session_path, alert: "GitHub sign-in did not complete. Try again."
  end

  def destroy
    terminate_session
    redirect_to technologies_path
  end
end
