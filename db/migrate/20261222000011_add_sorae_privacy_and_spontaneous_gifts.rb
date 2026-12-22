# frozen_string_literal: true
class AddSoraePrivacyAndSpontaneousGifts < ActiveRecord::Migration[7.2]
  def up
    add_column :sorae_tournaments, :visibility_mode, :string, null: false, default: "public"
    add_column :sorae_tournaments, :visibility_fields, :jsonb
    add_column :sorae_tournaments, :share_token, :string, limit: 64
    add_column :sorae_tournaments, :spontaneous_gifts, :jsonb, null: false, default: []
    add_column :sorae_tournament_weighings, :request_key, :string, limit: 64
    add_index :sorae_tournament_weighings, [:tournament_id, :request_key], unique: true,
      where: "request_key IS NOT NULL", name: "idx_sorae_weigh_request_key"
    remove_check_constraint :sorae_tournament_seat_events, name: "sorae_seat_event_action_valid"
    add_check_constraint :sorae_tournament_seat_events, "action IN ('check_in', 'move', 'check_out', 'edit_session', 'extend_session', 'new_session', 'reserve', 'unreserve', 'move_reservation')", name: "sorae_seat_event_action_valid"
  end
  def down
    raise ActiveRecord::IrreversibleMigration, "Preserve privacy, gifts and request identifiers."
  end
end
