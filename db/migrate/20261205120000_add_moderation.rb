class AddModeration < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :suspended_at, :datetime

    # Append-only. The only home of a moderation reason.
    create_table :moderation_events do |t|
      t.references :actor, null: false, foreign_key: { to_table: :users }
      t.string :action, null: false
      t.references :target, polymorphic: true, null: false
      t.text :reason
      t.datetime :created_at, null: false
    end
  end
end
