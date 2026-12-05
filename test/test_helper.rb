# SimpleCov starts before the app loads, so code loaded at boot is counted.
require "simplecov"
SimpleCov.start "rails" do
  enable_coverage :branch
end

ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "support/upload_files"

# No test talks to GitHub: OmniAuth answers with whatever mock_github set.
OmniAuth.config.test_mode = true

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Each forked worker reports under its own command name, and SimpleCov merges them into one result.
    parallelize_setup { |worker| SimpleCov.command_name "#{SimpleCov.command_name}-#{worker}" }
    parallelize_teardown { |worker| SimpleCov.result }

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...

    teardown { OmniAuth.config.mock_auth.delete(:github) }

    # What GitHub answers on the next sign-in. +emails+ has the shape of its /user/emails response.
    def mock_github(uid:, username: "octocat", name: "The Octocat", avatar_url: "https://avatars.example.com/octocat", emails: [])
      OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
        provider: "github", uid: uid.to_s,
        info: { nickname: username, name: name, image: avatar_url },
        extra: { all_emails: emails }
      )
    end

    def sign_in_with_github
      post "/auth/github"
      follow_redirect!
    end

    def login_as(user)
      mock_github(uid: user.identities.find_by!(provider: "github").uid, username: user.username)
      sign_in_with_github
    end

    def logout
      delete session_path
    end
  end
end

module RateLimitTestHelpers
  # The test environment's cache stores nothing, so the limit's counter gets a real one for the block.
  def counting_rate_limits(controller)
    memory = ActiveSupport::Cache::MemoryStore.new
    store = controller.cache_store
    store.define_singleton_method(:increment) { |*args, **options| memory.increment(*args, **options) }
    yield
  ensure
    store.singleton_class.remove_method(:increment)
  end
end

module AdminTestHelpers
  def create_admin(uid: "9000", username: "the-admin")
    User.create!(role: "admin", username: username).tap { |admin| admin.identities.create!(provider: "github", uid: uid) }
  end
end
