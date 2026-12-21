# frozen_string_literal: true

class AddSoraeSeatOccupancy < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_tournament_weighings, :weigh_note, :string, limit: 250

    create_table :sorae_tournament_seats do |t|
      t.bigint :tournament_id, null: false
      t.integer :seat, null: false
      t.boolean :occupied, null: false, default: false
      t.string :angler_label, limit: 50
      t.datetime :checked_in_at
      t.datetime :checked_out_at
      t.integer :updated_by_id, null: false
      t.timestamps
    end
    add_foreign_key :sorae_tournament_seats, :sorae_tournaments, column: :tournament_id, on_delete: :cascade
    add_index :sorae_tournament_seats, [:tournament_id, :seat], unique: true, name: "idx_sorae_seats_number"
    add_index :sorae_tournament_seats, [:tournament_id, :occupied], name: "idx_sorae_seats_occupied"
    add_check_constraint :sorae_tournament_seats, "seat BETWEEN 1 AND 500", name: "sorae_occupancy_seat_valid"

    create_table :sorae_tournament_seat_events do |t|
      t.bigint :tournament_id, null: false
      t.string :action, null: false, limit: 20
      t.integer :seat, null: false
      t.integer :target_seat
      t.string :angler_label, limit: 50
      t.integer :actor_id, null: false
      t.timestamps
    end
    add_foreign_key :sorae_tournament_seat_events, :sorae_tournaments, column: :tournament_id, on_delete: :cascade
    add_index :sorae_tournament_seat_events, [:tournament_id, :created_at], name: "idx_sorae_seat_events_time"
    add_check_constraint :sorae_tournament_seat_events, "seat BETWEEN 1 AND 500 AND (target_seat IS NULL OR target_seat BETWEEN 1 AND 500)", name: "sorae_seat_event_numbers"
    add_check_constraint :sorae_tournament_seat_events, "action IN ('check_in', 'move', 'check_out')", name: "sorae_seat_event_action_valid"
  end
end
