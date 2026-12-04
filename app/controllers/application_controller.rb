class ApplicationController < ActionController::Base
  include Authentication
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern, block: -> { render_unsupported_browser }

  private
    # The static 406 page styles itself with a <style> block, which the Content
    # Security Policy only allows with this request's nonce.
    def render_unsupported_browser
      page = Rails.public_path.join("406-unsupported-browser.html").read
      page = page.sub("<style>", %(<style nonce="#{content_security_policy_nonce}">))
      render html: page.html_safe, layout: false, status: :not_acceptable
    end
end
