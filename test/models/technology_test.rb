require "test_helper"

class TechnologyTest < ActiveSupport::TestCase
  test "rejects a blank name" do
    technology = Technology.new(name: "", github_url: "https://github.com/owner/repo")

    assert_not technology.valid?
    assert_includes technology.errors[:name], "can't be blank"
  end

  test "rejects a name already taken by a fixture" do
    technology = Technology.new(name: technologies(:rails).name, github_url: "https://github.com/owner/repo")

    assert_not technology.valid?
    assert_includes technology.errors[:name], "has already been taken"
  end

  test "accepts a GitHub repository URL with dots and dashes" do
    assert Technology.new(name: "dotted", github_url: "https://github.com/my-org.io/repo.js-x").valid?
  end

  test "rejects a host that only looks like github.com" do
    technology = Technology.new(name: "lookalike", github_url: "https://githubXcom/a/b")

    assert_not technology.valid?
    assert_includes technology.errors[:github_url], "must be a valid GitHub repository URL"
  end

  test "rejects a non-GitHub host" do
    technology = Technology.new(name: "gitlab", github_url: "https://gitlab.com/owner/repo")

    assert_not technology.valid?
    assert_includes technology.errors[:github_url], "must be a valid GitHub repository URL"
  end

  test "rejects an http GitHub URL" do
    technology = Technology.new(name: "insecure", github_url: "http://github.com/owner/repo")

    assert_not technology.valid?
    assert_includes technology.errors[:github_url], "must be a valid GitHub repository URL"
  end

  test "rejects a GitHub URL missing the repository segment" do
    technology = Technology.new(name: "no-repo", github_url: "https://github.com/owner")

    assert_not technology.valid?
    assert_includes technology.errors[:github_url], "must be a valid GitHub repository URL"
  end

  test "accepts a nil GitHub URL" do
    assert Technology.new(name: "nil-url", github_url: nil).valid?
  end

  test "accepts a blank GitHub URL" do
    assert Technology.new(name: "other", github_url: "").valid?
  end

  test "every fixture technology is valid" do
    Technology.find_each do |technology|
      assert technology.valid?, "#{technology.name} is invalid: #{technology.errors.full_messages.to_sentence}"
    end
  end
end
