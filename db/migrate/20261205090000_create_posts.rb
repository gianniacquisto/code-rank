class CreatePosts < ActiveRecord::Migration[8.1]
  def change
    create_table :posts do |t|
      # Looked up through the [author_id, published_at] index below.
      t.references :author, null: false, foreign_key: { to_table: :users }, index: false
      t.string :title, null: false
      t.string :slug, null: false, index: { unique: true }
      t.text :body, null: false, default: ""
      t.text :summary
      t.string :status, null: false, default: "draft"
      t.string :license, null: false, default: "CC-BY-4.0"
      # The first publish. It never changes, and the new-account limit counts by it.
      t.datetime :published_at
      t.timestamps

      t.index [ :author_id, :published_at ]
    end

    create_table :post_technologies do |t|
      t.references :post, null: false, foreign_key: true, index: false
      t.references :technology, null: false, foreign_key: true
      t.timestamps

      t.index [ :post_id, :technology_id ], unique: true
    end

    add_column :users, :accepted_license_at, :datetime
    # Which license version was accepted at accepted_license_at.
    add_column :users, :accepted_license, :string
  end
end
