# Gives technologies their ADR 0003 columns and backfills slug, github_repo and
# reviewed. Nothing is dropped: github_url and the stars table stay (COD-71).
# It runs at container boot on rows anyone could write, so no row may stop it.
class AddTechnologyPages < ActiveRecord::Migration[8.1]
  # What a stored github_url may look like and still name one repository.
  GITHUB_URL = %r{\A(?:https?://)?(?:www\.)?github\.com/([\w.-]+)/([\w.-]+?)(?:\.git)?/?\z}i

  # Only the table, so the backfill does not depend on the model of a later day.
  class Row < ActiveRecord::Base
    self.table_name = "technologies"
  end

  def change
    add_column :technologies, :slug, :string
    add_column :technologies, :reviewed, :boolean, null: false, default: false
    add_column :technologies, :description, :text
    add_column :technologies, :homepage_url, :string
    add_column :technologies, :github_repo, :string
    # Written only by GithubSyncJob.
    add_column :technologies, :github_stars, :integer
    add_column :technologies, :github_description, :text
    add_column :technologies, :github_archived, :boolean
    add_column :technologies, :github_pushed_at, :datetime
    add_column :technologies, :github_license, :string
    add_column :technologies, :github_language, :string
    add_column :technologies, :github_etag, :string
    add_column :technologies, :github_fetched_at, :datetime

    reversible { |direction| direction.up { backfill } }

    add_index :technologies, :slug, unique: true
    # GitHub does not tell Rails/Rails from rails/rails.
    add_index :technologies, "lower(github_repo)", unique: true, name: "index_technologies_on_lower_github_repo"

    create_table :technology_links do |t|
      t.references :from, null: false, foreign_key: { to_table: :technologies }, index: false
      t.references :to, null: false, foreign_key: { to_table: :technologies }
      t.string :kind, null: false
      t.timestamps

      t.index [ :from_id, :to_id, :kind ], unique: true
    end
  end

  private
    # Oldest first, so the oldest row keeps a repeated repository and the unnumbered slug.
    def backfill
      Row.reset_column_information
      slugs = Set.new
      repos = Set.new

      Row.order(:id).pluck(:id, :name, :github_url).each do |id, name, url|
        repo = repo_in(url)
        repo = nil if repo && !repos.add?(repo.downcase)

        base = text(name).parameterize.first(80).delete_suffix("-").presence || "technology-#{id}"
        slug = base
        number = 1
        slug = "#{base}-#{number += 1}" until slugs.add?(slug)

        Row.where(id: id).update_all(slug: slug, github_repo: repo, reviewed: true)
      end
    end

    def repo_in(url)
      match = GITHUB_URL.match(text(url).strip)
      match.captures.join("/") if match && match.captures.none? { |part| part == "." || part == ".." }
    end

    # Whatever the column holds, as valid UTF-8.
    def text(value)
      value.to_s.dup.force_encoding(Encoding::UTF_8).scrub("")
    end
end
