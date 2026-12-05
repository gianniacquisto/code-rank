# One technology per name, whatever its case, now that saving a post creates them.
#
# This runs when the production container boots, so it must not fail on the rows there:
# where two already share a name, it leaves them and the index out. The model's
# validation and the lookup on save still apply.
class AddUniqueIndexOnTechnologyNames < ActiveRecord::Migration[8.1]
  INDEX = "index_technologies_on_lower_name"

  def up
    # Grouped as the index compares them, so what passes here cannot be refused there.
    shared = select_values("SELECT lower(name) FROM technologies WHERE name IS NOT NULL GROUP BY lower(name) HAVING COUNT(*) > 1")

    if shared.empty?
      add_index :technologies, "lower(name)", unique: true, name: INDEX, if_not_exists: true
    else
      say "SKIPPED #{INDEX}: names held by more than one technology: #{shared.map(&:inspect).join(", ")}"
    end
  end

  def down
    remove_index :technologies, name: INDEX, if_exists: true
  end
end
