require "test_helper"

class TechnologyTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "rejects a blank name" do
    technology = Technology.new(name: "")

    assert_not technology.valid?
    assert_includes technology.errors[:name], "can't be blank"
  end

  test "rejects a name already taken, whatever its case" do
    technology = Technology.new(name: "RAILS")

    assert_not technology.valid?
    assert_includes technology.errors[:name], "has already been taken"
  end

  test "accepts a github_repo of owner and repository, with dots and dashes" do
    assert Technology.new(name: "dotted", github_repo: "my-org/repo.js_x-1").valid?
  end

  test "rejects a github_repo that is not owner/repository" do
    [ "owner", "owner/", "/repo", "a/b/c", "https://github.com/a/b", "a b/c", "a/..", "../a", "a/.", "a/b\nc/d", "a/b?x=1" ].each do |repo|
      technology = Technology.new(name: "bad", github_repo: repo)

      assert_not technology.valid?, "#{repo.inspect} was accepted"
      assert_includes technology.errors[:github_repo], "must be owner/repository"
    end
  end

  test "rejects a repository another technology has, whatever its case" do
    technology = Technology.new(name: "copy", github_repo: "Rails/Rails")

    assert_not technology.valid?
    assert_includes technology.errors[:github_repo], "has already been taken"
  end

  test "the database refuses a repeated repository too" do
    assert_raises(ActiveRecord::RecordNotUnique) do
      Technology.insert!({ name: "copy", slug: "copy", github_repo: "RAILS/rails" })
    end
  end

  test "the database refuses a repeated name, whatever its case" do
    assert_raises(ActiveRecord::RecordNotUnique) do
      Technology.insert!({ name: "RAILS", slug: "copy" })
    end
  end

  test "a blank github_repo is stored as nil, and many technologies have none" do
    first = Technology.create!(name: "first", github_repo: "")
    second = Technology.create!(name: "second", github_repo: nil)

    assert_nil first.reload.github_repo
    assert_nil second.reload.github_repo
  end

  test "derives the GitHub URL from github_repo" do
    assert_equal "https://github.com/rails/rails", technologies(:rails).github_url
    assert_nil Technology.new.github_url
  end

  test "accepts any https homepage and nothing else" do
    assert Technology.new(name: "home", homepage_url: "https://www.sqlite.org/index.html?x=1").valid?
    assert Technology.new(name: "home", homepage_url: "").valid?

    [ "http://sqlite.org", "javascript:alert(1)", "https://", "sqlite.org", "https://a b.org" ].each do |url|
      technology = Technology.new(name: "home", homepage_url: url)

      assert_not technology.valid?, "#{url.inspect} was accepted"
      assert_includes technology.errors[:homepage_url], "must be an https URL"
    end
  end

  test "takes its slug from the name, and keeps it when renamed" do
    technology = Technology.create!(name: "Apache Kafka")
    technology.update!(name: "Kafka")

    assert_equal "apache-kafka", technology.slug
    assert_equal "apache-kafka", technology.to_param
  end

  test "numbers a taken slug, and names one with nothing to take by id" do
    assert_equal %w[c c-2 c-3], [ "C", "C++", "C#" ].map { |name| Technology.create!(name: name).slug }

    nameless = Technology.create!(name: "!!!")
    assert_equal "technology-#{nameless.id}", nameless.slug
  end

  test "a new technology is unreviewed" do
    assert_not Technology.create!(name: "new").reviewed?
  end

  test "fetches from GitHub when created with a repository, and when the repository changes" do
    technology = nil
    assert_enqueued_jobs(1, only: GithubSyncJob) { technology = Technology.create!(name: "vite", github_repo: "vitejs/vite") }
    assert_enqueued_with(job: GithubSyncJob, args: [ technology ])

    assert_enqueued_jobs(0) { technology.update!(description: "Builds.") }
    assert_enqueued_jobs(1, only: GithubSyncJob) { technology.update!(github_repo: "vitejs/other") }
    assert_enqueued_jobs(0) { technology.update!(github_repo: nil) }
    assert_enqueued_jobs(0) { Technology.create!(name: "none") }
  end

  test "another repository drops the facts fetched for the old one" do
    technology = technologies(:rails)
    technology.update_columns(github_stars: 5, github_etag: "\"a\"", github_fetched_at: Time.current, github_archived: true)

    technology.update!(github_repo: "rails/other")

    assert_equal [ nil, nil, nil, nil ], technology.reload.values_at(:github_stars, :github_etag, :github_fetched_at, :github_archived)
  end

  test "keeps github_url and stars out of the model, in the database" do
    assert_not_includes Technology.column_names, "github_url"
    assert Technology.connection.column_exists?(:technologies, :github_url)
    assert Technology.connection.table_exists?(:stars)
  end

  test "every fixture technology is valid" do
    Technology.find_each do |technology|
      assert technology.valid?, "#{technology.name} is invalid: #{technology.errors.full_messages.to_sentence}"
    end
  end
end
