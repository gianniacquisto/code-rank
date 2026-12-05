# The full-text index of posts, see Post::Searchable. It only adds a table and
# fills it from posts. Plain SQL, so it does not depend on the models.
class CreatePostSearch < ActiveRecord::Migration[8.1]
  def up
    # A row's rowid is its post's id.
    create_virtual_table :post_search, :fts5, [ "title", "summary", "body", "tokenize='porter unicode61'" ]
    execute "INSERT INTO post_search (rowid, title, summary, body) SELECT id, title, COALESCE(summary, ''), body FROM posts"
  end

  def down
    drop_table :post_search
  end
end
