require "test_helper"

# The full-text index behind Post.search, kept by callbacks.
class PostSearchTest < ActiveSupport::TestCase
  setup do
    users(:one).update!(created_at: 1.year.ago)
    @post = users(:one).posts.create!(title: "Heron", summary: "Wading.", body: "Long legs.")
  end

  test "every post is indexed as saved, drafts too" do
    assert_equal [ @post ], Post.search("heron wading legs").to_a

    @post.update!(title: "Egret", summary: nil)

    assert_empty Post.search("heron")
    assert_equal [ @post ], Post.search("egret legs").to_a
  end

  test "an edit followed by another save in one transaction is indexed" do
    Post.transaction do
      @post.update!(body: "Webbed feet.")
      @post.update!(status: :published, published_at: Time.current)
    end

    assert_equal [ @post ], Post.search("webbed").to_a
  end

  test "a destroyed post leaves the index" do
    @post.destroy!

    assert_equal 0, indexed
  end

  test "rebuild_search_index indexes the posts again, whatever the index held" do
    Post.connection.execute("DELETE FROM post_search")
    Post.connection.execute("INSERT INTO post_search (rowid, title, summary, body) VALUES (999999, 'stale', '', '')")

    Post.rebuild_search_index

    assert_equal [ @post ], Post.search("heron").to_a
    assert_equal Post.count, indexed
  end

  private
    def indexed
      Post.connection.select_value("SELECT COUNT(*) FROM post_search")
    end
end
