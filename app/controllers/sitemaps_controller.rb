# Rendered on request, see docs/adr/0004-sitemap-rendered-on-request.md.
class SitemapsController < ApplicationController
  allow_unauthenticated_access

  # List only pages an anonymous visitor gets a 200 for.
  def show
    @entries = [ { loc: root_url, changefreq: "daily", priority: "1.0" } ]
    [ posts_url, topics_url ].each do |url|
      @entries << { loc: url, changefreq: "daily", priority: "0.6" }
    end
    @entries << { loc: license_url, changefreq: "monthly", priority: "0.3" }
    Topic.order(:id).pluck(:slug).each do |slug|
      @entries << { loc: topic_url(slug), changefreq: "weekly", priority: "0.6" }
    end
    Technology.listed.order(:id).pluck(:id, :slug, :updated_at).each do |id, slug, updated_at|
      @entries << { loc: technology_url(Technology.param_for(id, slug)), lastmod: updated_at.utc.iso8601, changefreq: "weekly", priority: "0.8" }
    end
    Post.publicly_visible.order(:id).pluck(:slug, :updated_at).each do |slug, updated_at|
      @entries << { loc: post_url(slug), lastmod: updated_at.utc.iso8601, changefreq: "weekly", priority: "0.8" }
    end

    expires_in 1.hour, public: true
    fresh_when etag: @entries
  end
end
