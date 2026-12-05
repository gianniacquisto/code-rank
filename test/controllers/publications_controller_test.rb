require "test_helper"

class PublicationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @author = users(:one)
    @author.update!(created_at: 1.year.ago)
    @draft = @author.posts.create!(title: "A title", body: "Some prose.")
  end

  test "the first publish asks for the CC BY 4.0 agreement and stores it, and later ones do not ask" do
    login_as @author
    get post_path(@draft)
    assert_select "a[href=?]", new_post_publication_path(@draft), "Publish"

    get new_post_publication_path(@draft)
    assert_select "form[action=?][data-turbo=false] input[type=checkbox][name=accept_license][required]", post_publication_path(@draft)
    assert_select "form a[href='https://creativecommons.org/licenses/by/4.0/']"

    post post_publication_path(@draft)
    assert_response :unprocessable_entity
    assert @draft.reload.draft?
    assert_nil @author.reload.accepted_license_at

    freeze_time do
      post post_publication_path(@draft), params: { accept_license: "1" }
      assert_equal [ Time.current, "CC-BY-4.0" ], [ @author.reload.accepted_license_at, @author.accepted_license ]
    end
    assert_redirected_to post_path(@draft)
    assert @draft.reload.published?
    follow_redirect!
    assert_select ".flash-notice", "Published."

    second = @author.posts.create!(title: "Second", body: "b")
    get new_post_publication_path(second)
    assert_select "input[name=accept_license]", false
    assert_no_changes -> { @author.reload.accepted_license_at } do
      travel(1.day) { post post_publication_path(second) }
    end
    assert second.reload.published?
  end

  test "the publish page tells every author the licence and links how licences work" do
    @author.update!(accepted_license_at: Time.current, accepted_license: "CC-BY-4.0")

    [ @author, users(:two) ].each do |user|
      login_as user
      draft = user.posts.create!(title: "By #{user.id}", body: "b")
      get new_post_publication_path(draft)

      assert_select "main p", "Your post is published under CC BY 4.0. How licences work on Code Rank." do
        assert_select "a[href=?]", "https://creativecommons.org/licenses/by/4.0/", "CC BY 4.0"
        assert_select "a[href=?]", "/license", "How licences work on Code Rank."
      end
      logout
    end
  end

  test "a published draft is readable by a guest" do
    login_as @author
    post post_publication_path(@draft), params: { accept_license: "1" }
    logout

    get post_path(@draft)

    assert_response :success
  end

  test "only the author publishes: not a guest, another user or an admin" do
    post post_publication_path(@draft), params: { accept_license: "1" }
    assert_redirected_to new_session_path

    login_as users(:two)
    get new_post_publication_path(@draft)
    assert_response :not_found
    post post_publication_path(@draft), params: { accept_license: "1" }
    assert_response :not_found

    admin = User.create!(role: "admin", username: "the-admin")
    admin.identities.create!(provider: "github", uid: "9000")
    login_as admin
    get new_post_publication_path(@draft)
    assert_response :forbidden
    post post_publication_path(@draft), params: { accept_license: "1" }
    assert_response :forbidden

    assert @draft.reload.draft?
    assert_nil admin.reload.accepted_license_at
  end

  test "a published or removed post has no publish step" do
    login_as @author
    assert @draft.publish

    get new_post_publication_path(@draft)
    assert_redirected_to post_path(@draft)

    @draft.removed!
    post post_publication_path(@draft), params: { accept_license: "1" }
    assert_response :not_found
    assert @draft.reload.removed?
  end

  test "a new account is told at its fourth publish in 24 hours" do
    @author.update!(created_at: 1.day.ago)
    3.times { |n| assert @author.posts.create!(title: "Earlier #{n}", body: "b").publish }
    login_as @author

    post post_publication_path(@draft), params: { accept_license: "1" }

    assert_response :unprocessable_entity
    assert_select ".error-messages li", "New accounts can publish 3 posts in 24 hours. Try again later."
    assert @draft.reload.draft?
    assert_nil @author.reload.accepted_license_at
  end
end
