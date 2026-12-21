# frozen_string_literal: true

class AddSoraeEditHistoryAndRichContent < ActiveRecord::Migration[7.2]
  def up
    add_column :sorae_tournaments, :rules_blocks, :jsonb
    add_column :sorae_tournament_media, :award_key, :string, limit: 50
    remove_check_constraint :sorae_tournament_media, name: "sorae_media_kind_valid"
    add_check_constraint :sorae_tournament_media, "kind IN ('event_logo', 'pond_logo', 'award_photo', 'prize_photo', 'rule_photo')", name: "sorae_media_kind_valid"
    add_check_constraint :sorae_tournament_media, "(kind = 'prize_photo' AND award_key IS NOT NULL) OR (kind <> 'prize_photo' AND award_key IS NULL)", name: "sorae_prize_key_valid"
    add_index :sorae_tournament_media, [:tournament_id, :award_key], unique: true, where: "kind = 'prize_photo'", name: "idx_sorae_prize_photo_key"
    create_table :sorae_tournament_change_logs do |t|
      t.bigint :tournament_id, null: false
      t.integer :actor_id, null: false
      t.string :action, null: false, limit: 50
      t.string :reason, limit: 200
      t.jsonb :before_data, null: false, default: {}
      t.jsonb :after_data, null: false, default: {}
      t.timestamps
    end
    add_foreign_key :sorae_tournament_change_logs, :sorae_tournaments, column: :tournament_id, on_delete: :cascade
    add_index :sorae_tournament_change_logs, [:tournament_id, :id], name: "idx_sorae_change_log_event"
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Keep rich rules, prize photos and edit history."
  end
end
