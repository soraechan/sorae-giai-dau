# frozen_string_literal: true

class AddSoraeSupplementedSeatEvents < ActiveRecord::Migration[7.2]
  OLD_ACTIONS = %w[check_in move check_out edit_session extend_session new_session reserve unreserve move_reservation].freeze
  TABLE = :sorae_tournament_seat_events
  CONSTRAINT = "sorae_seat_event_action_valid"
  INDEX = "idx_sorae_supplement_unique_seat"

  def up
    replace_constraint(OLD_ACTIONS + ["supplement"])
    add_index TABLE, [:tournament_id, :seat], unique: true, where: "action = 'supplement'", name: INDEX
  end

  def down
    if select_value("SELECT 1 FROM sorae_tournament_seat_events WHERE action = 'supplement' LIMIT 1")
      raise ActiveRecord::IrreversibleMigration, "Supplemented seat history must be preserved"
    end
    remove_index TABLE, name: INDEX
    replace_constraint(OLD_ACTIONS)
  end

  private

  def replace_constraint(actions)
    remove_check_constraint TABLE, name: CONSTRAINT
    add_check_constraint TABLE, "action IN (#{actions.map { |value| connection.quote(value) }.join(', ')})", name: CONSTRAINT
  end
end
