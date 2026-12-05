require "test_helper"

class PostTest < ActiveSupport::TestCase
  setup do
    @author = users(:one)
    @author.update!(created_at: 1.day.ago)
  end

  test "a new post is a draft under CC BY 4.0 with a slug from its title" do
    post = create_post(title: "Why we picked SQLite!")

    assert post.draft?
    assert_equal "why-we-picked-sqlite", post.slug
    assert_equal "CC-BY-4.0", post.license
    assert_nil post.published_at
  end

  test "a taken slug gets a suffix, and a title with nothing to slug still gets one" do
    assert_equal "same", create_post(title: "Same").slug
    assert_equal "same-2", create_post(title: "Same").slug
    assert_equal "post", create_post(title: "!!!").slug
    assert_equal "new-2", create_post(title: "New").slug, "/posts/new is the form"
  end

  test "the slug follows the title while a draft and is fixed from the first publish" do
    post = create_post(title: "First")
    post.update!(title: "Second")
    assert_equal "second", post.slug

    assert post.publish
    post.update!(title: "Third")
    assert_equal "second", post.slug
  end

  test "a removed post keeps its slug and nobody else gets it" do
    removed = create_post(title: "Gone")
    assert removed.publish
    removed.removed!

    assert_equal "gone", removed.reload.slug
    assert_equal "gone-2", create_post(title: "Gone").slug
    assert_not @author.destroy, "deleting the author would free the slug"
    assert Post.exists?(removed.id)
  end

  test "title and the lengths are checked, and a published post cannot lose its body" do
    assert_not Post.new(author: @author, title: " ").valid?
    assert_not Post.new(author: @author, title: "a" * 201).valid?
    assert_not Post.new(author: @author, title: "t", summary: "a" * 1001).valid?
    assert_not Post.new(author: @author, title: "t", body: "a" * 100_001).valid?

    post = create_post
    assert post.publish
    assert_not post.update(body: "")
  end

  test "publishing needs a body" do
    post = create_post(body: "")

    assert_not post.publish
    assert post.reload.draft?
    assert_nil post.published_at
  end

  test "published_at is the first publish and never changes" do
    post = create_post
    travel_to(Time.utc(2026, 1, 2)) { assert post.publish }
    travel_to(Time.utc(2026, 3, 4)) do
      assert post.publish
      post.update!(body: "edited")
    end

    assert_equal Time.utc(2026, 1, 2), post.reload.published_at
  end

  test "a removed post cannot be published back" do
    post = create_post
    post.removed!

    assert_not post.publish
    assert post.reload.removed?
  end

  test "an account younger than 7 days publishes at most 3 posts in 24 hours" do
    3.times { assert create_post.publish }
    fourth = create_post

    assert_not fourth.publish
    assert_includes fourth.errors.full_messages.to_sentence, "3 posts in 24 hours"
    assert fourth.reload.draft?

    travel 25.hours
    assert fourth.publish
  end

  test "posts removed after publishing still count toward the limit" do
    3.times { create_post.tap(&:publish).removed! }

    assert_not create_post.publish
  end

  test "an account 7 days old has no limit" do
    @author.update!(created_at: 7.days.ago)

    4.times { assert create_post.publish }
  end

  test "drafts are visible to the author and admins, removed posts to admins only" do
    other = users(:two)
    admin = User.create!(role: "admin")
    draft = create_post
    published = create_post.tap(&:publish)
    removed = create_post.tap(&:publish).tap(&:removed!)

    assert_equal [ true, true, false, false ], [ @author, admin, other, nil ].map { |user| draft.visible_to?(user) }
    assert_equal [ true, true, true, true ], [ @author, admin, other, nil ].map { |user| published.visible_to?(user) }
    assert_equal [ false, true, false, false ], [ @author, admin, other, nil ].map { |user| removed.visible_to?(user) }
  end

  test "the author and admins edit, except that the author cannot edit a removed post" do
    other = users(:two)
    admin = User.create!(role: "admin")
    post = create_post

    assert_equal [ true, true, false, false ], [ @author, admin, other, nil ].map { |user| post.editable_by?(user) }

    post.removed!
    assert_equal [ false, true, false, false ], [ @author, admin, other, nil ].map { |user| post.editable_by?(user) }
  end

  test "publicly_visible is published posts whose author is not suspended, and agrees with visible_to?" do
    shown = create_post(title: "Shown")
    assert shown.publish
    draft = create_post(title: "Draft")
    removed = create_post(title: "Removed")
    assert removed.publish
    removed.removed!
    hidden = users(:two).posts.create!(title: "Hidden", body: "b")
    assert hidden.publish
    users(:two).update!(suspended_at: Time.current)

    assert_equal [ shown ], Post.publicly_visible.to_a
    assert_equal [ true, false, false, false ], [ shown, draft, removed, hidden ].map { |post| post.reload.visible_to?(nil) }
  end

  test "a moderation event cannot be changed or deleted" do
    admin = User.create!(role: "admin")
    post = create_post
    assert post.publish
    assert post.remove(by: admin, reason: "Spam.")
    event = ModerationEvent.sole

    assert_raises(ActiveRecord::ReadOnlyRecord) { event.update!(reason: "Other.") }
    assert_raises(ActiveRecord::ReadOnlyRecord) { event.destroy }
    assert_equal "Spam.", ModerationEvent.sole.reason
  end

  private
    def create_post(title: "A title", body: "Some prose.", **attributes)
      @author.posts.create!(title: title, body: body, **attributes)
    end
end
