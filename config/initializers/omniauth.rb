# Sign in with GitHub, the only way in. The request phase is POST only, the
# OmniAuth default, and omniauth-rails_csrf_protection checks its token.
# The id and secret live in Rails credentials (see README.md and CONTEXT.md).
Rails.application.config.middleware.use OmniAuth::Builder do
  provider :github,
    Rails.application.credentials.dig(:github, :client_id),
    Rails.application.credentials.dig(:github, :client_secret),
    scope: "read:user,user:email"
end

OmniAuth.config.logger = Rails.logger

# OmniAuth raises on a failed sign-in in development. Send it to /auth/failure everywhere.
OmniAuth.config.failure_raise_out_environments = []
