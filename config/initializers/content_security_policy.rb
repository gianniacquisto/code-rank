# Be sure to restart your server when you modify this file.

# Application-wide Content Security Policy, enforced.
# See https://guides.rubyonrails.org/security.html#content-security-policy-header
#
# No inline styles or event handlers, and no other hosts except GitHub's avatar
# host for images and github.com as a form target for sign-in. A tag that has to
# be inline carries the request's nonce; a feature that needs another source
# extends the list here. The one exception to "no inline styles" is the page of a
# post with a mermaid diagram, see PostsController.

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src     :self
    policy.script_src      :self
    policy.style_src       :self
    # The avatar host is for post authors. Images from other hosts stay blocked.
    policy.img_src         :self, :data, "https://avatars.githubusercontent.com"
    policy.font_src        :self
    policy.object_src      :none
    policy.base_uri        :self
    # Chrome applies form-action to the redirect that follows the POST to /auth/github.
    policy.form_action     :self, "https://github.com"
    policy.frame_ancestors :none
  end

  # A fresh nonce per request. Not the session id, which anonymous visitors lack.
  config.content_security_policy_nonce_generator = ->(request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src style-src]

  # Adds the nonce to stylesheet_link_tag, javascript_include_tag and javascript_tag.
  config.content_security_policy_nonce_auto = true
end
