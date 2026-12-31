# frozen_string_literal: true
class AddEntryNumbersAndGroups < ActiveRecord::Migration[7.2]
  def up
    add_column :sorae_tournaments, :entry_sequence, :integer, default: 0, null: false
    add_column :sorae_tournaments, :attendance_closed_at, :datetime
    add_column :sorae_tournaments, :public_entry_list, :boolean, default: false, null: false
    add_column :sorae_tournament_entries, :entry_number, :integer
    add_column :sorae_tournament_entries, :group_key, :string
    add_column :sorae_tournament_entries, :group_name, :string, limit: 120
    add_column :sorae_tournament_entries, :fee_due, :bigint
    add_column :sorae_tournament_entries, :recorded_paid, :bigint
    execute <<~SQL
      UPDATE sorae_tournament_entries AS e SET entry_number = numbered.n
      FROM (SELECT id, row_number() OVER (PARTITION BY tournament_id ORDER BY id) AS n FROM sorae_tournament_entries) AS numbered
      WHERE e.id = numbered.id
    SQL
    execute <<~SQL
      UPDATE sorae_tournaments AS t SET entry_sequence = counts.n
      FROM (SELECT tournament_id, max(entry_number) AS n FROM sorae_tournament_entries GROUP BY tournament_id) AS counts
      WHERE t.id = counts.tournament_id
    SQL
    change_column_null :sorae_tournament_entries, :entry_number, false
    add_index :sorae_tournament_entries, [:tournament_id, :entry_number], unique: true, name: "idx_sorae_entry_number"
  end

  def down
    remove_index :sorae_tournament_entries, name: "idx_sorae_entry_number"
    remove_columns :sorae_tournament_entries, :entry_number, :group_key, :group_name, :fee_due, :recorded_paid
    remove_columns :sorae_tournaments, :entry_sequence, :attendance_closed_at, :public_entry_list
  end
end
