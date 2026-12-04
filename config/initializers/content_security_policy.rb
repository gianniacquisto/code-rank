# Be sure to restart your server when you modify this file.

# Application-wide Content Security Policy, enforced.
# See https://guides.rubyonrails.org/security.html#content-security-policy-header
#
# No inline styles, event handlers or other hosts. A tag that has to be inline
# carries the request's nonce; a feature that needs another source extends the
# list here.

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src     :self
    policy.script_src      :self
    policy.style_src       :self
    policy.img_src         :self, :data
    policy.font_src        :self
    policy.object_src      :none
    policy.base_uri        :self
    policy.form_action     :self
    policy.frame_ancestors :none
  end

  # A fresh nonce per request. Not the session id, which anonymous visitors lack.
  config.content_security_policy_nonce_generator = ->(request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src style-src]

  # Adds the nonce to stylesheet_link_tag, javascript_include_tag and javascript_tag.
  config.content_security_policy_nonce_auto = true
end
