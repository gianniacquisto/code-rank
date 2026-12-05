# The dataset as one download, built on request, see docs/export.md.
class ExportsController < ApplicationController
  allow_unauthenticated_access

  # Building it reads every publicly visible post, so each address gets few.
  rate_limit to: 30, within: 1.hour

  def show
    # no-cache: a copy is revalidated every time, so a removed post does not live on in a cache.
    # Set as parts: Rails drops "private" from a written header that says no-cache.
    response.cache_control.merge!(no_cache: true, extras: [ "private" ])
    return unless stale?(etag: [ Export.version, root_url ])

    response.headers["Content-Disposition"] = 'attachment; filename="code-rank-export.json"'
    render json: Export.new(urls: self)
  end
end
