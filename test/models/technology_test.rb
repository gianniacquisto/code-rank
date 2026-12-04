require "test_helper"

class TechnologyTest < ActiveSupport::TestCase
  test "rejects a host that only looks like github.com" do
    technology = Technology.new(name: "lookalike", github_url: "https://githubXcom/a/b")

    assert_not technology.valid?
    assert_includes technology.errors[:github_url], "must be a valid GitHub repository URL"
  end

  test "accepts a GitHub repository URL" do
    assert Technology.new(name: "other", github_url: "https://github.com/rails/rails").valid?
  end

  test "accepts a blank GitHub URL" do
    assert Technology.new(name: "other", github_url: "").valid?
  end
end
