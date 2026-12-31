# frozen_string_literal: true
class EntryOrderAndTrashRetention < ActiveRecord::Migration[7.2]
  def up
    add_column :sorae_tournaments, :entry_order_locked_at, :datetime
    add_column :sorae_tournaments, :purge_after, :datetime
    add_column :sorae_tournament_entries, :registrant_name, :string, limit: 120
    add_column :sorae_tournament_entries, :actual_angler, :string, limit: 120
    execute <<~SQL
      UPDATE sorae_tournaments SET entry_order_locked_at = CURRENT_TIMESTAMP
      WHERE status != 'open' OR EXISTS (SELECT 1 FROM sorae_tournament_entries e WHERE e.tournament_id = sorae_tournaments.id AND (e.seat IS NOT NULL OR e.received_at IS NOT NULL))
    SQL
    # Give pre-upgrade trash a full recovery window; never purge immediately.
    execute "UPDATE sorae_tournaments SET purge_after = GREATEST(deleted_at + INTERVAL '15 days', CURRENT_TIMESTAMP + INTERVAL '15 days') WHERE deleted_at IS NOT NULL"
    add_index :sorae_tournaments, :purge_after, where: "deleted_at IS NOT NULL", name: "idx_sorae_trash_expiry"
  end
  def down
    remove_index :sorae_tournaments, name: "idx_sorae_trash_expiry"
    remove_columns :sorae_tournaments, :entry_order_locked_at, :purge_after
    remove_columns :sorae_tournament_entries, :registrant_name, :actual_angler
  end
end
