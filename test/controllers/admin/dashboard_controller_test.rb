require "test_helper"

class Admin::DashboardControllerTest < ActionDispatch::IntegrationTest
  include AdminTestHelpers

  setup do
    @member = users(:one)
    @admin = create_admin
  end

  test "an admin sees recent posts, newest first and without drafts, recent signups and suspended users" do
    older = travel(-1.day) { publish("Older") }
    removed = publish("Removed one")
    assert removed.remove(by: @admin, reason: "Spam.")
    @member.posts.create!(title: "A draft", body: "b")
    assert users(:two).suspend(by: @admin, reason: "Spam.")
    login_as @admin

    get admin_root_path

    assert_response :success
    assert_select "#recent-posts tbody tr", 2
    assert_select "#recent-posts tbody tr:first-child a[href=?]", post_path(removed), "Removed one"
    assert_select "#recent-posts a[href=?]", admin_post_removal_path(removed), "Restore"
    assert_select "#recent-posts a[href=?]", admin_post_removal_path(older), "Remove"
    assert_select "#recent-signups a[href=?]", admin_user_suspension_path(@member), "Suspend"
    assert_select "#recent-signups a[href=?]", admin_user_suspension_path(@admin), false
    assert_select "#suspended-users a[href=?]", admin_user_suspension_path(users(:two)), "Unsuspend"
    assert_select "#suspended-users tbody tr", 1
  end

  test "a signed-in non-admin is refused, and a guest is sent to sign in" do
    get admin_root_path
    assert_redirected_to new_session_path

    login_as @member
    get admin_root_path
    assert_response :forbidden
  end

  test "only an admin is offered the admin links, in the nav and on a post" do
    published = publish("Live")
    links = [ admin_root_path, admin_post_removal_path(published), admin_user_suspension_path(@member) ]

    [ nil, @member, users(:two) ].each do |visitor|
      login_as visitor if visitor
      get post_path(published)
      assert_response :success
      links.each { |link| assert_select "a[href=?]", link, false }
    end

    login_as @admin
    get post_path(published)
    links.each { |link| assert_select "a[href=?]", link }
  end

  private
    def publish(title)
      @member.posts.create!(title: title, body: "b").tap { |post| assert post.publish }
    end
end
