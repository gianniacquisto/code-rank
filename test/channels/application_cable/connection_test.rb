require "test_helper"

class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  setup do
    @session = users(:one).sessions.create!
    cookies.signed[:session_id] = @session.id
  end

  test "connects with a live session cookie" do
    connect

    assert_equal users(:one), connection.current_user
  end

  test "rejects an expired session" do
    @session.update_column(:updated_at, 31.days.ago)

    assert_reject_connection { connect }
  end
end
