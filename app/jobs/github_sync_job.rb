require "net/http"

# Fetches what GitHub says about technologies' repositories, see
# docs/technologies.md. It is the one writer of Technology::FETCHED_COLUMNS.
# With a technology it fetches that one; without, every one that has a repository.
class GithubSyncJob < ApplicationJob
  API_HOST = "api.github.com"
  # The first request and two redirects, which a renamed repository answers with.
  MAX_REQUESTS = 3

  Failed = Class.new(StandardError)
  RateLimited = Class.new(StandardError)

  # What leaves a technology as it was.
  FAILURES = [ Failed, JSON::ParserError, URI::InvalidURIError, SocketError, SystemCallError, IOError,
    Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse, Net::ProtocolError, Zlib::Error ].freeze

  discard_on ActiveJob::DeserializationError

  def perform(technology = nil)
    technologies = technology ? [ technology ] : stalest_first
    technologies.each { |one| sync(one) if one.github_repo }
  rescue RateLimited => error
    # Every later request would be refused too. The next run starts with what this one left.
    Rails.logger.warn("GitHub rate limit refused a request, stopping: #{error.message}")
  end

  private
    def stalest_first
      Technology.where.not(github_repo: nil).order(Arel.sql("github_fetched_at IS NOT NULL, github_fetched_at, id"))
    end

    def sync(technology)
      repo = technology.github_repo
      response = get("/repos/#{repo}", technology.github_etag)
      # Matches nothing when the repository changed while GitHub was answering.
      row = Technology.where(id: technology.id, github_repo: repo)

      case response
      when Net::HTTPNotModified
        row.update_all(github_fetched_at: Time.current)
      when Net::HTTPOK
        row.update_all(facts(response).merge(github_fetched_at: Time.current, updated_at: Time.current))
      else
        raise RateLimited, "#{repo}, HTTP #{response.code}, resets at #{response["X-RateLimit-Reset"] || "unknown"}" if rate_limit?(response)
        raise Failed, "HTTP #{response.code}"
      end
    rescue *FAILURES => error
      Rails.logger.warn("GitHub fetch of #{repo} failed: #{error.class}: #{error.message}")
    end

    # Follows redirects within the API only, so the token goes nowhere else.
    def get(path, etag)
      uri = URI::HTTPS.build(host: API_HOST).merge(path)

      MAX_REQUESTS.times do
        request = Net::HTTP::Get.new(uri, headers(etag))
        response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 10) { |http| http.request(request) }
        return response unless response.is_a?(Net::HTTPMovedPermanently) || response.is_a?(Net::HTTPFound) || response.is_a?(Net::HTTPTemporaryRedirect)

        uri = uri.merge(response["Location"].to_s)
        raise Failed, "redirected away from the API" unless uri.is_a?(URI::HTTPS) && uri.host == API_HOST
      end

      raise Failed, "too many redirects"
    end

    # Without a token GitHub answers too, 60 times an hour.
    def headers(etag)
      token = Rails.application.credentials.dig(:github, :api_token)
      {
        "Accept" => "application/vnd.github+json",
        "User-Agent" => "code-rank.com",
        "Authorization" => ("Bearer #{token}" if token.present?),
        "If-None-Match" => etag
      }.compact
    end

    def rate_limit?(response)
      response.code == "429" ||
        (response.code == "403" && (response["X-RateLimit-Remaining"] == "0" || response["Retry-After"].present?))
    end

    def facts(response)
      repository = JSON.parse(response.body.to_s.dup.force_encoding(Encoding::UTF_8))
      raise Failed, "not a repository" unless repository.is_a?(Hash) && repository["stargazers_count"].is_a?(Integer)

      license = repository.dig("license", "spdx_id")
      {
        github_stars: repository["stargazers_count"],
        github_description: repository["description"],
        github_archived: repository["archived"],
        github_pushed_at: repository["pushed_at"],
        # GitHub's word for a license it cannot name.
        github_license: (license unless license == "NOASSERTION"),
        github_language: repository["language"],
        github_etag: response["ETag"]
      }
    end
end
