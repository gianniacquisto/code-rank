# Sign-in moves from email and password to GitHub.
# password_digest and adminFlag stay until production has backups (COD-59);
# User ignores both columns.
class SwitchToGithubSignIn < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :username, :string
    add_column :users, :name, :string
    add_column :users, :avatar_url, :string
    add_column :users, :role, :string, null: false, default: "member"
    change_column_null :users, :email_address, true
    change_column_null :users, :password_digest, true

    create_table :identities do |t|
      t.references :user, null: false, foreign_key: true
      t.string :provider, null: false
      t.string :uid, null: false
      t.timestamps
      t.index [ :provider, :uid ], unique: true
    end

    # No migration creates adminFlag: only databases loaded from schema.rb have it, production does not.
    execute "UPDATE users SET role = 'admin' WHERE adminFlag = 1" if column_exists?(:users, :adminFlag)
    # Every password-era cookie stops working. Cannot be undone.
    execute "DELETE FROM sessions"
  end

  # Fails, rather than inventing data, once an account without an email or a password exists.
  def down
    drop_table :identities

    change_column_null :users, :password_digest, false
    change_column_null :users, :email_address, false
    remove_column :users, :role
    remove_column :users, :avatar_url
    remove_column :users, :name
    remove_column :users, :username
  end
end
