require "test_helper"
require "fugit"
require_relative "../support/github_stub"

class GithubSyncJobTest < ActiveSupport::TestCase
  include GithubStub

  REPOSITORY = {
    stargazers_count: 57_000, description: "Ruby on Rails \u{1F6E4}", archived: false,
    pushed_at: "2026-12-01T10:20:30Z", license: { spdx_id: "MIT" }, language: "Ruby"
  }.freeze

  setup do
    @rails = technologies(:rails)
    technologies(:django).update_columns(github_repo: nil)
    technologies(:react).update_columns(github_repo: nil)
  end

  test "a 200 stores what GitHub says, with its ETag and the time" do
    travel_to Time.utc(2026, 12, 5, 4) do
      requests = stub_github(github_response(200, body: REPOSITORY, headers: { "ETag" => 'W/"one"' })) do
        GithubSyncJob.perform_now(@rails)
      end

      assert_equal [ "/repos/rails/rails" ], requests.map(&:path)
      assert_equal "code-rank.com", requests.first["User-Agent"]
      assert_nil requests.first["Authorization"]
      assert_nil requests.first["If-None-Match"]
    end

    @rails.reload
    assert_equal [ 57_000, "Ruby on Rails \u{1F6E4}", false, "MIT", "Ruby", 'W/"one"' ],
      @rails.values_at(:github_stars, :github_description, :github_archived, :github_license, :github_language, :github_etag)
    assert_equal Time.utc(2026, 12, 1, 10, 20, 30), @rails.github_pushed_at
    assert_equal Time.utc(2026, 12, 5, 4), @rails.github_fetched_at
  end

  test "a license GitHub cannot name, and no license, are stored as none" do
    [ { spdx_id: "NOASSERTION" }, nil ].each do |license|
      @rails.update_columns(github_license: "MIT")

      stub_github(github_response(200, body: REPOSITORY.merge(license: license))) { GithubSyncJob.perform_now(@rails) }

      assert_nil @rails.reload.github_license
    end
  end

  test "a 304 only bumps the date" do
    @rails.update_columns(github_stars: 5, github_etag: '"one"', github_fetched_at: 2.days.ago)
    before = @rails.reload.attributes

    requests = stub_github(github_response(304)) { GithubSyncJob.perform_now(@rails) }

    assert_equal '"one"', requests.first["If-None-Match"]
    assert_in_delta Time.current, @rails.reload.github_fetched_at, 1.second
    assert_equal before.except("github_fetched_at"), @rails.attributes.except("github_fetched_at")
  end

  test "an error keeps the values and the date, and is logged" do
    @rails.update_columns(github_stars: 5, github_etag: '"one"', github_fetched_at: 2.days.ago)
    before = @rails.reload.attributes

    [
      github_response(500), github_response(404), github_response(200, body: "<html>"), github_response(200, body: {}),
      ->(_) { raise SocketError, "no network" }, ->(_) { raise Net::ReadTimeout }
    ].each do |answer|
      log = capture_log { stub_github(answer) { GithubSyncJob.perform_now(@rails) } }

      assert_equal before, @rails.reload.attributes
      assert_match "rails/rails", log
    end
  end

  test "sends the token from the credentials when there is one" do
    credentials = Rails.application.credentials
    credentials.define_singleton_method(:dig) { |*keys| "test-token" if keys == %i[ github api_token ] }

    requests = stub_github(github_response(200, body: REPOSITORY)) { GithubSyncJob.perform_now(@rails) }

    assert_equal "Bearer test-token", requests.first["Authorization"]
  ensure
    credentials.singleton_class.remove_method(:dig)
  end

  test "follows a moved repository on api.github.com, and no further" do
    moved = ->(request) do
      if request.path == "/repos/rails/rails"
        github_response(301, headers: { "Location" => "https://api.github.com/repositories/8514" })
      else
        github_response(200, body: REPOSITORY)
      end
    end
    requests = stub_github(moved) { GithubSyncJob.perform_now(@rails) }
    assert_equal [ "/repos/rails/rails", "/repositories/8514" ], requests.map(&:path)
    assert_equal 57_000, @rails.reload.github_stars

    away = github_response(301, headers: { "Location" => "https://example.com/repos/rails/rails" })
    assert_equal 1, stub_github(away) { GithubSyncJob.perform_now(@rails) }.size

    loops = github_response(301, headers: { "Location" => "https://api.github.com/repositories/8514" })
    assert_equal 3, stub_github(loops) { GithubSyncJob.perform_now(@rails) }.size
  end

  test "without a technology, fetches every one with a repository, the longest unfetched first" do
    technologies(:django).update_columns(github_repo: "django/django", github_fetched_at: 1.day.ago)
    technologies(:react).update_columns(github_repo: "facebook/react", github_fetched_at: nil)
    @rails.update_columns(github_fetched_at: 2.days.ago)
    Technology.create!(name: "homegrown")

    answer = ->(request) { request.path.include?("rails") ? github_response(500) : github_response(200, body: REPOSITORY) }
    requests = stub_github(answer) { GithubSyncJob.perform_now }

    assert_equal %w[ /repos/facebook/react /repos/rails/rails /repos/django/django ], requests.map(&:path)
    assert_equal 57_000, technologies(:django).reload.github_stars
  end

  test "a rate limit refusal is logged and ends the run" do
    technologies(:django).update_columns(github_repo: "django/django")
    [
      github_response(403, headers: { "X-RateLimit-Remaining" => "0", "X-RateLimit-Reset" => "1796443200" }),
      github_response(429),
      github_response(403, headers: { "Retry-After" => "60" })
    ].each do |refusal|
      requests = nil
      log = capture_log { requests = stub_github(refusal) { GithubSyncJob.perform_now } }

      assert_equal 1, requests.size
      assert_match(/rate limit/i, log)
      assert_nil @rails.reload.github_fetched_at
    end
  end

  test "a technology that has lost its repository is not asked about" do
    @rails.update_columns(github_repo: nil)

    assert_empty stub_github(github_response(500)) { GithubSyncJob.perform_now(@rails) }
  end

  test "updates a row the validations would refuse today" do
    @rails.update_columns(homepage_url: "http://rubyonrails.org")
    assert_not @rails.valid?

    stub_github(github_response(200, body: REPOSITORY)) { GithubSyncJob.perform_now(@rails) }

    assert_equal 57_000, @rails.reload.github_stars
  end

  test "runs daily in production" do
    task = YAML.load_file(Rails.root.join("config/recurring.yml")).fetch("production").fetch("sync_github_facts")

    assert_equal "GithubSyncJob", task.fetch("class")
    assert Fugit.parse(task.fetch("schedule")).is_a?(Fugit::Cron)
  end

  private
    def capture_log
      output = StringIO.new
      logger = ActiveSupport::Logger.new(output)
      Rails.logger.broadcast_to(logger)
      yield
      output.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
    end
end
