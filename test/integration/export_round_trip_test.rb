require "test_helper"
require_relative "../support/export_importer"

class ExportRoundTripTest < ActionDispatch::IntegrationTest
  setup do
    author = users(:one)
    author.update!(created_at: 1.year.ago, name: "Ada")
    rails = technologies(:rails)
    rails.update_columns(github_stars: 57_000, github_description: "Ruby on Rails", github_archived: false,
      github_pushed_at: Time.utc(2026, 12, 1), github_license: "MIT", github_language: "Ruby", github_fetched_at: Time.utc(2026, 12, 5, 4))
    homegrown = Technology.create!(name: "Homegrown", description: "Ours.", homepage_url: "https://example.org")
    TechnologyLink.create!(from: homegrown, to: rails, kind: "based_on")
    post = author.posts.create!(title: "Why SQLite", summary: "One box.", body: "# Because", technologies: [ rails, homegrown ], topics: [ topics(:llms) ])
    assert post.publish
  end

  test "importing the export into an empty database reproduces it" do
    get "/export.json"
    original = response.parsed_body
    before = snapshot

    empty_database
    assert_no_enqueued_jobs do
      ExportImporter.import(original)
    end

    assert_equal before, snapshot
    get "/export.json"
    assert_equal original, response.parsed_body
  end

  private
    # What the export promises to carry, read from the database.
    def snapshot
      {
        posts: Post.publicly_visible.order(:slug).map do |post|
          [ post.attributes.except("id"), post.technologies.map(&:slug).sort, post.topics.map(&:slug).sort ]
        end,
        technologies: Technology.order(:slug).map do |technology|
          [ technology.attributes.except("id", "github_etag"), technology.links.map { |link| [ link.kind, link.to.slug ] } ]
        end,
        topics: Topic.order(:slug).map { |topic| [ topic.attributes.except("id", "parent_id"), topic.parent&.slug ] },
        authors: User.where(id: Post.publicly_visible.select(:author_id)).order(:id).map do |user|
          [ user.id, user.display_name, user.username, user.identities.order(:uid).pluck(:provider, :uid) ]
        end
      }
    end

    def empty_database
      [ PostTechnology, PostTopic, TechnologyLink, ModerationEvent, Session, Identity, Post, User, Technology ].each(&:delete_all)
      Topic.where.not(parent_id: nil).delete_all
      Topic.delete_all
    end
end
