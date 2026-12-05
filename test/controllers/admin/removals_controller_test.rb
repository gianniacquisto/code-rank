require "test_helper"

class Admin::RemovalsControllerTest < ActionDispatch::IntegrationTest
  include AdminTestHelpers

  setup do
    @author = users(:one)
    @admin = create_admin
    @post = @author.posts.create!(title: "A title", body: "Some prose.")
    assert @post.publish
  end

  test "an admin removes a published post with a reason: gone for the public and the sitemap, and logged" do
    published_at = @post.published_at
    login_as @admin

    get admin_post_removal_path(@post)
    assert_select "form[action=?] textarea[name=reason][required]", admin_post_removal_path(@post)

    assert_difference "ModerationEvent.count", 1 do
      post admin_post_removal_path(@post), params: { reason: "  Spam.  " }
    end
    assert_redirected_to admin_post_removal_path(@post)

    assert_equal [ "removed", published_at ], [ @post.reload.status, @post.published_at ]
    assert_event "remove_post", @post, "Spam."

    logout
    get post_path(@post)
    assert_response :not_found
    get sitemap_path
    assert_not_includes response.body, post_url(@post)
  end

  test "removal needs a reason" do
    login_as @admin

    assert_no_difference "ModerationEvent.count" do
      post admin_post_removal_path(@post), params: { reason: "   " }
    end

    assert_response :unprocessable_entity
    assert_select ".error-messages li", "Reason can't be blank"
    assert @post.reload.published?
  end

  test "only a published post can be removed" do
    draft = @author.posts.create!(title: "Draft", body: "b")
    login_as @admin

    get admin_post_removal_path(draft)
    assert_select "textarea[name=reason]", false

    assert_no_difference "ModerationEvent.count" do
      post admin_post_removal_path(draft), params: { reason: "Spam." }
    end
    assert_response :unprocessable_entity
    assert draft.reload.draft?
  end

  test "restore returns a removed post to published, keeps its first publish date, and is logged" do
    published_at = @post.published_at
    assert @post.remove(by: @admin, reason: "Spam.")
    login_as @admin

    get admin_post_removal_path(@post)
    assert_select ".moderation-history", /Spam\./

    travel 1.day do
      assert_difference "ModerationEvent.count", 1 do
        delete admin_post_removal_path(@post)
      end
    end
    assert_redirected_to admin_post_removal_path(@post)
    assert_equal [ "published", published_at ], [ @post.reload.status, @post.published_at ]
    assert_event "restore_post", @post, nil

    logout
    get post_path(@post)
    assert_response :success
  end

  test "a restore the post does not validate for says why and stays a restore" do
    assert @post.remove(by: @admin, reason: "Spam.")
    @post.update!(body: "")
    login_as @admin

    assert_no_difference "ModerationEvent.count" do
      delete admin_post_removal_path(@post)
    end

    assert_response :unprocessable_entity
    assert_select ".error-messages li", "Body can't be blank"
    assert_select "input[type=submit][value=?]", "Restore post"
    assert @post.reload.removed?
  end

  test "only a removed post can be restored" do
    draft = @author.posts.create!(title: "Draft", body: "b")
    login_as @admin

    [ draft, @post ].each do |record|
      assert_no_difference "ModerationEvent.count" do
        delete admin_post_removal_path(record)
      end
      assert_response :unprocessable_entity
    end
    assert draft.reload.draft?
  end

  test "a signed-in non-admin is refused, their own post included" do
    removed = @author.posts.create!(title: "Gone", body: "b")
    assert removed.publish
    assert removed.remove(by: @admin, reason: "Spam.")
    login_as @author

    assert_no_difference "ModerationEvent.count" do
      get admin_post_removal_path(@post)
      assert_response :forbidden
      post admin_post_removal_path(@post), params: { reason: "Mine." }
      assert_response :forbidden
      delete admin_post_removal_path(removed)
      assert_response :forbidden
    end
    assert_equal [ "published", "removed" ], [ @post.reload.status, removed.reload.status ]
  end

  test "a guest is sent to sign in" do
    removed = @author.posts.create!(title: "Gone", body: "b")
    assert removed.publish
    assert removed.remove(by: @admin, reason: "Spam.")

    assert_no_difference "ModerationEvent.count" do
      get admin_post_removal_path(@post)
      assert_redirected_to new_session_path
      post admin_post_removal_path(@post), params: { reason: "No." }
      assert_redirected_to new_session_path
      delete admin_post_removal_path(removed)
      assert_redirected_to new_session_path
    end
    assert_equal [ "published", "removed" ], [ @post.reload.status, removed.reload.status ]
  end

  private
    def assert_event(action, target, reason)
      event = ModerationEvent.order(:id).last
      assert_equal [ @admin, action, target, reason ], [ event.actor, event.action, event.target, event.reason ]
    end
end
