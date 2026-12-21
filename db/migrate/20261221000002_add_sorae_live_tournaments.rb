# frozen_string_literal: true

class AddSoraeLiveTournaments < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_tournaments, :mode, :string, null: false, default: "registered"
    add_column :sorae_tournaments, :manual_count, :integer, null: false, default: 0
    add_column :sorae_tournaments, :fee_text, :text
    add_column :sorae_tournaments, :award_biggest, :string, limit: 250
    add_column :sorae_tournaments, :award_smallest, :string, limit: 250
    add_column :sorae_tournaments, :award_mode, :string, null: false, default: "both"
    add_column :sorae_tournaments, :qualifying_species, :string, limit: 80
    add_column :sorae_tournaments, :min_weight_grams, :integer, null: false, default: 0
    add_column :sorae_tournaments, :one_award_per_seat, :boolean, null: false, default: true
    add_column :sorae_tournaments, :photo_required, :boolean, null: false, default: false
    add_column :sorae_tournaments, :actual_started_at, :datetime
    add_check_constraint :sorae_tournaments, "manual_count >= 0 AND manual_count <= capacity", name: "sorae_live_count_valid"
    add_check_constraint :sorae_tournaments, "min_weight_grams >= 0", name: "sorae_live_min_weight_valid"
    add_check_constraint :sorae_tournaments, "mode IN ('registered', 'live')", name: "sorae_tournament_mode_valid"
    add_check_constraint :sorae_tournaments, "award_mode IN ('both', 'biggest', 'smallest')", name: "sorae_award_mode_valid"

    create_table :sorae_tournament_weighings do |t|
      t.bigint :tournament_id, null: false
      t.integer :seat, null: false
      t.integer :weight_grams, null: false
      t.string :species, null: false, limit: 80
      t.datetime :weighed_at, null: false
      t.boolean :qualified, null: false, default: true
      t.string :qualification_note, limit: 250
      t.bigint :photo_upload_id
      t.integer :verified_by_id, null: false
      t.datetime :voided_at
      t.integer :voided_by_id
      t.string :void_reason, limit: 200
      t.timestamps
    end
    add_foreign_key :sorae_tournament_weighings, :sorae_tournaments, column: :tournament_id, on_delete: :cascade
    add_index :sorae_tournament_weighings, [:tournament_id, :weighed_at], name: "idx_sorae_weighings_time"
    add_index :sorae_tournament_weighings, [:tournament_id, :seat], name: "idx_sorae_weighings_seat"
    add_index :sorae_tournament_weighings, [:tournament_id, :qualified, :weight_grams], name: "idx_sorae_weighings_weight"
    add_check_constraint :sorae_tournament_weighings, "seat BETWEEN 1 AND 500", name: "sorae_weighing_seat_valid"
    add_check_constraint :sorae_tournament_weighings, "weight_grams BETWEEN 1 AND 1000000", name: "sorae_weighing_weight_valid"
  end
end
