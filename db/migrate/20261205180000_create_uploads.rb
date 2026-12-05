class CreateUploads < ActiveRecord::Migration[8.1]
  def change
    # Who owns each file under storage/uploads, for the quota and for moderation.
    create_table :uploads do |t|
      t.references :user, null: false, foreign_key: true
      # Relative to storage/uploads: <yyyy>/<random>.<ext>, and the address under /uploads.
      t.string :path, null: false, index: { unique: true }
      t.integer :byte_size, null: false
      t.string :content_type, null: false
      t.datetime :created_at, null: false
    end
  end
end
