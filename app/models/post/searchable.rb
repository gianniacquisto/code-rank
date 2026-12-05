# Full-text search over title, summary and body, in the FTS5 table post_search,
# where a row's rowid is its post's id. Every post is indexed, whatever its
# status: who may see a hit is for the query to say, see Post.publicly_visible.
#
# Kept by these callbacks, not by triggers, which db/schema.rb would not carry.
# So update_columns, update_all and plain SQL pass it by: after writing text that
# way, run Post.rebuild_search_index (bin/rails search:rebuild).
module Post::Searchable
  extend ActiveSupport::Concern

  INDEX_ROWS = "INSERT INTO post_search (rowid, title, summary, body) SELECT id, title, COALESCE(summary, ''), body FROM posts".freeze

  included do
    # Every save, not only one that changed the text: a callback sees the last
    # save of its transaction only.
    after_save_commit :index_for_search
    after_destroy_commit :unindex_for_search
  end

  class_methods do
    # The posts holding every word of +query+, best match first, then newest.
    # A word is quoted, so FTS5's own syntax in it is just text.
    def search(query)
      words = query.delete("\0").split
      return none if words.empty?

      match = words.map { |word| %("#{word.gsub('"', '""')}") }.join(" ")
      joins("INNER JOIN post_search ON post_search.rowid = posts.id")
        .where("post_search MATCH ?", match)
        .order(Arel.sql("bm25(post_search)"), published_at: :desc, id: :desc)
    end

    def rebuild_search_index
      transaction do
        connection.execute("DELETE FROM post_search")
        connection.execute(INDEX_ROWS)
      end
    end
  end

  private
    # From the row as it now is in the database, not from this object.
    def index_for_search
      transaction do
        unindex_for_search
        self.class.connection.execute(self.class.sanitize_sql([ "#{INDEX_ROWS} WHERE id = ?", id ]))
      end
    end

    def unindex_for_search
      self.class.connection.execute(self.class.sanitize_sql([ "DELETE FROM post_search WHERE rowid = ?", id ]))
    end
end
