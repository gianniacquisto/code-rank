require "test_helper"

class Admin::SuspensionsControllerTest < ActionDispatch::IntegrationTest
  include AdminTestHelpers

  setup do
    @member = users(:one)
    @admin = create_admin
    @published = @member.posts.create!(title: "Live", body: "Some prose.")
    assert @published.publish
    @draft = @member.posts.create!(title: "Unfinished", body: "b")
  end

  test "an admin suspends a user with a reason: sessions end, posts are hidden with their status kept, and it is logged" do
    @member.sessions.create!
    @member.sessions.create!
    login_as @admin

    get admin_user_suspension_path(@member)
    assert_select "form[action=?] textarea[name=reason][required]", admin_user_suspension_path(@member)

    assert_difference "ModerationEvent.count", 1 do
      post admin_user_suspension_path(@member), params: { reason: "Spam account." }
    end
    assert_redirected_to admin_user_suspension_path(@member)

    assert @member.reload.suspended?
    assert_empty @member.sessions
    assert_equal [ "published", "draft" ], [ @published.reload.status, @draft.reload.status ]
    assert_event "suspend_user", "Spam account."

    # An admin still sees everything.
    [ @published, @draft ].each do |record|
      get post_path(record)
      assert_response :success
    end
    get post_path(@published)
    assert_select ".post-status", /author is suspended/

    logout
    [ @published, @draft ].each do |record|
      get post_path(record)
      assert_response :not_found
    end
    login_as users(:two)
    get post_path(@published)
    assert_response :not_found
    get sitemap_path
    assert_not_includes response.body, post_url(@published)
  end

  test "unsuspending brings the posts back as they were, and is logged" do
    published_at = @published.published_at
    assert @member.suspend(by: @admin, reason: "Spam.")
    login_as @admin

    get admin_user_suspension_path(@member)
    assert_select ".moderation-history", /Spam\./

    assert_difference "ModerationEvent.count", 1 do
      delete admin_user_suspension_path(@member), params: { reason: "Appeal accepted." }
    end
    assert_redirected_to admin_user_suspension_path(@member)
    assert_not @member.reload.suspended?
    assert_event "unsuspend_user", "Appeal accepted."
    assert_equal [ "published", published_at ], [ @published.reload.status, @published.published_at ]
    assert @draft.reload.draft?

    logout
    get post_path(@published)
    assert_response :success
    get post_path(@draft)
    assert_response :not_found
    get sitemap_path
    assert_includes response.body, post_url(@published)

    login_as @member
    get post_path(@draft)
    assert_response :success
  end

  test "suspension needs a reason" do
    login_as @admin

    assert_no_difference "ModerationEvent.count" do
      post admin_user_suspension_path(@member)
    end

    assert_response :unprocessable_entity
    assert_select ".error-messages li", "Reason can't be blank"
    assert_not @member.reload.suspended?
  end

  test "nobody can suspend an admin or themselves" do
    other_admin = create_admin(uid: "9001", username: "second-admin")
    other_admin.sessions.create!
    login_as @admin

    [ @admin, other_admin ].each do |target|
      get admin_user_suspension_path(target)
      assert_select "textarea[name=reason]", false

      assert_no_difference [ "ModerationEvent.count", "Session.count" ] do
        post admin_user_suspension_path(target), params: { reason: "No." }
      end
      assert_response :unprocessable_entity
      assert_not target.reload.suspended?
    end
  end

  test "suspending twice, or unsuspending a user who is not suspended, changes and logs nothing" do
    login_as @admin

    assert_no_difference "ModerationEvent.count" do
      delete admin_user_suspension_path(@member)
    end
    assert_response :unprocessable_entity

    assert @member.suspend(by: @admin, reason: "Spam.")
    suspended_at = @member.suspended_at
    travel 1.hour do
      assert_no_difference "ModerationEvent.count" do
        post admin_user_suspension_path(@member), params: { reason: "Again." }
      end
    end
    assert_response :unprocessable_entity
    assert_equal suspended_at, @member.reload.suspended_at
  end

  test "a signed-in non-admin is refused" do
    suspended = users(:two)
    assert suspended.suspend(by: @admin, reason: "Spam.")
    other = User.create!(username: "third")
    other.identities.create!(provider: "github", uid: "3003")
    login_as other

    assert_no_difference "ModerationEvent.count" do
      get admin_user_suspension_path(@member)
      assert_response :forbidden
      post admin_user_suspension_path(@member), params: { reason: "Rival." }
      assert_response :forbidden
      delete admin_user_suspension_path(suspended)
      assert_response :forbidden
    end
    assert_not @member.reload.suspended?
    assert suspended.reload.suspended?
  end

  test "a guest is sent to sign in" do
    suspended = users(:two)
    assert suspended.suspend(by: @admin, reason: "Spam.")

    assert_no_difference "ModerationEvent.count" do
      get admin_user_suspension_path(@member)
      assert_redirected_to new_session_path
      post admin_user_suspension_path(@member), params: { reason: "No." }
      assert_redirected_to new_session_path
      delete admin_user_suspension_path(suspended)
      assert_redirected_to new_session_path
    end
    assert_not @member.reload.suspended?
    assert suspended.reload.suspended?
  end

  private
    def assert_event(action, reason)
      event = ModerationEvent.order(:id).last
      assert_equal [ @admin, action, @member, reason ], [ event.actor, event.action, event.target, event.reason ]
    end
end
