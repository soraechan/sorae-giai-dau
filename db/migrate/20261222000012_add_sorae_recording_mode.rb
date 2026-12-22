# frozen_string_literal: true
class AddSoraeRecordingMode < ActiveRecord::Migration[7.2]
  def up
    add_column :sorae_tournaments, :recording_mode, :string, null: false, default: "weight"
    add_check_constraint :sorae_tournaments, "recording_mode IN ('weight', 'count', 'flexible')", name: "sorae_recording_mode_valid"
    change_column_null :sorae_tournament_weighings, :weight_grams, true
  end

  def down
    # Never invent weights or delete unweighed fish to roll back.
    raise ActiveRecord::IrreversibleMigration, "Restore a pre-upgrade backup to roll back unweighed fish."
  end
end
