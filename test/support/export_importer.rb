# Loads a /export.json document into an empty database. It exists to prove the
# format carries what it says, see docs/export.md. insert_all skips callbacks, so
# slugs and fetched facts arrive as exported and nothing is fetched from GitHub.
module ExportImporter
  def self.import(export)
    authors(export.fetch("authors"))
    technologies = technologies(export.fetch("technologies"))
    topics = topics(export.fetch("topics"))
    posts(export.fetch("posts"), technologies, topics)
  end

  def self.authors(authors)
    authors.each do |author|
      accounts = author.fetch("accounts")
      User.insert_all!([ { id: author.fetch("id"), name: author.fetch("name"), username: accounts.first&.fetch("login") } ])
      accounts.each do |account|
        Identity.insert_all!([ { user_id: author.fetch("id"), provider: account.fetch("provider"), uid: account.fetch("id") } ])
      end
    end
  end

  # Answers the new ids by slug.
  def self.technologies(technologies)
    ids = technologies.to_h do |technology|
      github = technology.fetch("sources").find { |source| source["kind"] == "github" } || {}
      row = technology.slice("slug", "name", "reviewed", "description", "homepage_url", "created_at", "updated_at")
      row.merge!("github_repo" => github["id"])
      %w[stars description archived pushed_at license language fetched_at].each { |fact| row["github_#{fact}"] = github[fact] }
      [ row["slug"], insert(Technology, row) ]
    end

    technologies.each do |technology|
      technology.fetch("links").each do |link|
        insert(TechnologyLink, "from_id" => ids.fetch(technology["slug"]), "to_id" => ids.fetch(link["to"]), "kind" => link["kind"])
      end
    end
    ids
  end

  # Parents come before their children in the export.
  def self.topics(topics)
    topics.each_with_object({}) do |topic, ids|
      row = topic.slice("slug", "name", "description", "reviewed", "created_at", "updated_at")
      row["parent_id"] = topic["parent"] && ids.fetch(topic["parent"])
      ids[row["slug"]] = insert(Topic, row)
    end
  end

  def self.posts(posts, technology_ids, topic_ids)
    posts.each do |post|
      row = post.slice("slug", "title", "summary", "body", "author_id", "license", "published_at", "created_at", "updated_at")
      id = insert(Post, row.merge("status" => "published"))
      post.fetch("technologies").each { |slug| insert(PostTechnology, "post_id" => id, "technology_id" => technology_ids.fetch(slug)) }
      post.fetch("topics").each { |slug| insert(PostTopic, "post_id" => id, "topic_id" => topic_ids.fetch(slug)) }
    end
  end

  def self.insert(model, row)
    model.insert_all!([ row ], returning: :id).first.fetch("id")
  end
  private_class_method :authors, :technologies, :topics, :posts, :insert
end
