# frozen_string_literal: true

class AddSoraeSessionsAndMedia < ActiveRecord::Migration[7.2]
  def up
    add_column :sorae_tournaments, :seat_warning_minutes, :integer, null: false, default: 30
    add_check_constraint :sorae_tournaments, "seat_warning_minutes BETWEEN 1 AND 180", name: "sorae_warning_minutes_valid"
    add_column :sorae_tournament_seats, :session_starts_at, :datetime
    add_column :sorae_tournament_seats, :session_ends_at, :datetime
    add_check_constraint :sorae_tournament_seats, "session_ends_at IS NULL OR (session_starts_at IS NOT NULL AND session_ends_at > session_starts_at)", name: "sorae_session_time_valid"
    add_column :sorae_tournament_seat_events, :session_starts_at, :datetime
    add_column :sorae_tournament_seat_events, :session_ends_at, :datetime
    remove_check_constraint :sorae_tournament_seat_events, name: "sorae_seat_event_action_valid"
    add_check_constraint :sorae_tournament_seat_events, "action IN ('check_in', 'move', 'check_out', 'edit_session', 'extend_session', 'new_session')", name: "sorae_seat_event_action_valid"

    create_table :sorae_tournament_media do |t|
      t.bigint :tournament_id, null: false
      t.integer :upload_id, null: false
      t.string :kind, null: false, limit: 20
      t.string :caption, limit: 200
      t.integer :created_by_id, null: false
      t.timestamps
    end
    add_foreign_key :sorae_tournament_media, :sorae_tournaments, column: :tournament_id, on_delete: :cascade
    add_index :sorae_tournament_media, [:tournament_id, :kind]
    add_index :sorae_tournament_media, [:tournament_id, :kind], unique: true, where: "kind IN ('event_logo', 'pond_logo')", name: "idx_sorae_unique_logos"
    add_check_constraint :sorae_tournament_media, "kind IN ('event_logo', 'pond_logo', 'award_photo')", name: "sorae_media_kind_valid"
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Keep session history and award media; restore a tested backup instead."
  end
end
