# Production runs db:prepare at boot, which seeds only a database it creates, so
# the starting topics reach it here. A database loaded from db/schema.rb never
# runs this: db/seeds.rb reads the same list.
class SeedTopics < ActiveRecord::Migration[8.1]
  def up
    Topic.reset_column_information
    Topic.seed!
  end

  # Insert-only. Rolling back CreateTopics drops the table.
  def down
  end
end
