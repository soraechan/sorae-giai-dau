# frozen_string_literal: true

class AddSoraeSettlementReservationsAndPrograms < ActiveRecord::Migration[7.2]
  def up
    add_column :sorae_tournaments, :stopped_at, :datetime
    add_column :sorae_tournament_weighings, :caught_at, :datetime
    execute "UPDATE sorae_tournament_weighings SET caught_at = weighed_at WHERE caught_at IS NULL"
    add_column :sorae_tournament_seats, :reserved, :boolean, null: false, default: false
    add_column :sorae_tournament_seats, :reservation_name, :string, limit: 100
    add_column :sorae_tournament_seats, :reservation_at, :datetime
    add_column :sorae_tournament_seats, :reservation_note, :string, limit: 250
    add_check_constraint :sorae_tournament_seats, "NOT (occupied AND reserved)", name: "sorae_reserved_not_occupied"
    remove_check_constraint :sorae_tournament_seat_events, name: "sorae_seat_event_action_valid"
    add_check_constraint :sorae_tournament_seat_events, "action IN ('check_in', 'move', 'check_out', 'edit_session', 'extend_session', 'new_session', 'reserve', 'unreserve')", name: "sorae_seat_event_action_valid"
    add_column :sorae_tournaments, :rules_markdown, :boolean, null: false, default: false
    add_column :sorae_tournaments, :program_kind, :string, null: false, default: "tournament"
    add_column :sorae_tournaments, :recurrence_auto, :boolean, null: false, default: false
    add_column :sorae_tournaments, :recurrence_days, :jsonb, null: false, default: []
    add_column :sorae_tournaments, :source_template_id, :bigint
    add_column :sorae_tournaments, :occurrence_date, :date
    add_index :sorae_tournaments, [:source_template_id, :occurrence_date], unique: true, where: "source_template_id IS NOT NULL", name: "idx_sorae_tournament_recurrence"
    add_check_constraint :sorae_tournaments, "program_kind IN ('tournament', 'event', 'daily')", name: "sorae_program_kind_valid"
    create_table :sorae_gift_programs do |t|
      t.bigint :tournament_id, null: false
      t.string :title, limit: 100, null: false
      t.string :reward, limit: 200, null: false
      t.integer :photo_upload_id
      t.datetime :starts_at, null: false
      t.datetime :ends_at, null: false
      t.integer :stock
      t.datetime :stopped_at
      t.string :species, limit: 80
      t.integer :min_weight_grams, default: 0, null: false
      t.integer :fish_per_gift, default: 1, null: false
      t.integer :seat_limit
      t.boolean :manual, default: false, null: false
      t.boolean :stackable, default: true, null: false
      t.timestamps
    end
    add_foreign_key :sorae_gift_programs, :sorae_tournaments, column: :tournament_id, on_delete: :cascade
    add_index :sorae_gift_programs, :tournament_id
    add_check_constraint :sorae_gift_programs, "ends_at > starts_at AND (stock IS NULL OR stock >= 0) AND fish_per_gift >= 1 AND (seat_limit IS NULL OR seat_limit >= 1)", name: "sorae_gift_config_valid"
    create_table :sorae_gift_grants do |t|
      t.bigint :gift_program_id, null: false
      t.bigint :weighing_id, null: false
      t.integer :seat, null: false
      t.jsonb :fish_ids, null: false, default: []
      t.boolean :approved, null: false, default: false
      t.datetime :delivered_at
      t.integer :delivered_by_id
      t.timestamps
    end
    add_foreign_key :sorae_gift_grants, :sorae_gift_programs, column: :gift_program_id, on_delete: :cascade
    add_foreign_key :sorae_gift_grants, :sorae_tournament_weighings, column: :weighing_id, on_delete: :cascade
    add_index :sorae_gift_grants, [:gift_program_id, :weighing_id], unique: true, name: "idx_sorae_unique_gift_fish"

  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Preserve settlement, reservations and programs."
  end
end
