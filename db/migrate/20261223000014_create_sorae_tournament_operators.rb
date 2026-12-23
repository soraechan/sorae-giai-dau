# frozen_string_literal: true

class CreateSoraeTournamentOperators < ActiveRecord::Migration[7.2]
  def change
    create_table :sorae_tournament_operators do |t|
      t.references :tournament, null: false, foreign_key: { to_table: :sorae_tournaments, on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :granted_by_id, null: false
      t.timestamps
    end
    add_index :sorae_tournament_operators, [:tournament_id, :user_id], unique: true, name: "idx_sorae_operator_unique"
  end
end
