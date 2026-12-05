require "test_helper"

class TopicTest < ActiveSupport::TestCase
  test "the slug comes from the name" do
    topic = Topic.create!(name: "  Event   streaming ")

    assert_equal [ "Event streaming", "event-streaming", "event-streaming" ], [ topic.name, topic.slug, topic.to_param ]
    assert_not topic.reviewed
  end

  test "a name is taken whatever its case" do
    topic = Topic.new(name: "ai")

    assert_not topic.valid?
    assert topic.errors.of_kind?(:name, :taken)
  end

  test "the database refuses a name that differs only in case" do
    assert_raises(ActiveRecord::RecordNotUnique) do
      Topic.insert_all!([ { name: "aI", slug: "another" } ])
    end
  end

  test "a slug is unique, never blank and never new" do
    [ "Web-dev", "日本語", "New" ].each do |name|
      topic = Topic.new(name: name)

      assert_not topic.valid?, name
      assert topic.errors[:slug].any?, name
    end
  end

  test "a parent must be a root" do
    root, child = topics(:ai), topics(:llms)

    assert Topic.new(name: "RAG", parent: root).valid?
    assert_not Topic.new(name: "Prompting", parent: child).valid?, "a third level"
    assert_not root.tap { |topic| topic.parent = topics(:data) }.valid?, "a topic with children cannot become a child"
    data = topics(:data)
    data.parent = data
    assert_not data.valid?, "its own parent"
  end

  test "seeding adds the topics in db/topics.yml as reviewed roots and children, once" do
    PostTopic.delete_all
    Topic.where.not(parent_id: nil).delete_all
    Topic.delete_all

    2.times { Topic.seed! }

    tree = Topic.where(parent_id: nil).in_name_order.to_h { |root| [ root.name, root.children.pluck(:name).sort ] }
    assert_equal({
      "AI" => [ "Agents", "Evaluation", "LLMs", "RAG", "Vector search" ],
      "Data" => [ "Data engineering", "Lakehouse", "Streaming", "Warehousing" ],
      "Web dev" => [ "Auth", "Backend", "Databases", "Deployment", "Frontend" ]
    }, tree)
    assert Topic.all.all? { |topic| topic.reviewed? && topic.valid? && topic.description.present? }
  end

  test "seeding only inserts: a topic that exists keeps what it has" do
    topics(:ai).update!(name: "Ai", description: "Edited by an admin.")

    Topic.seed!

    assert_equal [ "Ai", "Edited by an admin." ], topics(:ai).reload.values_at(:name, :description)
    assert_equal "Ai", Topic.find_by!(slug: "rag").parent.name
  end
end
