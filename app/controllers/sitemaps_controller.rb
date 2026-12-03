# Rendered on request, see docs/adr/0004-sitemap-rendered-on-request.md.
class SitemapsController < ApplicationController
  allow_unauthenticated_access

  # List only pages an anonymous visitor gets a 200 for.
  def show
    @entries = [ { loc: root_url, changefreq: "daily", priority: "1.0" } ]

    expires_in 1.hour, public: true
    fresh_when etag: @entries
  end
end
