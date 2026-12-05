class CreateTopics < ActiveRecord::Migration[8.1]
  def change
    create_table :topics do |t|
      t.string :name, null: false
      t.string :slug, null: false, index: { unique: true }
      # Only a root can be a parent, see Topic.
      t.references :parent, foreign_key: { to_table: :topics }
      t.text :description
      t.boolean :reviewed, null: false, default: false
      t.timestamps

      t.index "lower(name)", unique: true, name: "index_topics_on_lower_name"
    end

    create_table :post_topics do |t|
      t.references :post, null: false, foreign_key: true, index: false
      t.references :topic, null: false, foreign_key: true
      t.timestamps

      t.index [ :post_id, :topic_id ], unique: true
    end
  end
end
