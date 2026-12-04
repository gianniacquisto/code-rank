require "test_helper"
require "rake"

class UsersRakeTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("users:promote")
    Rake::Task["users:promote"].reenable
  end

  test "promote makes the user with that username an admin and says so" do
    assert_output(/user-one is now an admin/) { promote "user-one" }

    assert users(:one).reload.admin?
    assert users(:two).reload.member?
  end

  test "an unknown username raises" do
    error = assert_raises(RuntimeError) { promote "nobody" }

    assert_match "nobody", error.message
  end

  # An account from before GitHub sign-in has no username, and must not be picked up by a blank one.
  test "no username raises" do
    users(:one).update!(username: nil)

    assert_raises(RuntimeError) { promote nil }
    assert users(:one).reload.member?
  end

  # A GitHub login can be renamed and taken by someone else before the first holder signs in again.
  test "a username held by two accounts raises" do
    users(:two).update!(username: "user-one")

    assert_raises(RuntimeError) { promote "user-one" }
    assert_not User.admin.exists?
  end

  private
    def promote(username)
      Rake::Task["users:promote"].invoke(*username)
    end
end
