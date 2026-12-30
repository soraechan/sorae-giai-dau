# frozen_string_literal: true
class AddSoraeGiftDeliveryHistory < ActiveRecord::Migration[7.2]
  def up
    add_column :sorae_gift_programs, :rule_history, :jsonb, default: [], null: false
    add_column :sorae_gift_programs, :effective_from, :datetime
    add_column :sorae_gift_grants, :reward_snapshot, :string, limit: 200
    add_column :sorae_gift_grants, :title_snapshot, :string, limit: 100
    add_column :sorae_gift_grants, :session_key, :string, limit: 100
    add_column :sorae_gift_grants, :recipient_snapshot, :string, limit: 120
    add_column :sorae_gift_grants, :locked_entitlement, :boolean, default: false, null: false
    add_column :sorae_gift_grants, :manual_adjustment, :boolean, default: false, null: false
    add_column :sorae_gift_grants, :stackable_snapshot, :boolean
    add_column :sorae_gift_grants, :revoked_at, :datetime
    add_column :sorae_gift_grants, :approved_by_id, :integer
    add_column :sorae_gift_grants, :approved_at, :datetime
    change_column_null :sorae_gift_grants, :weighing_id, true
    add_check_constraint :sorae_gift_grants, "weighing_id IS NOT NULL OR manual_adjustment", name: "sorae_gift_grant_source"
    execute <<~SQL
      UPDATE sorae_gift_grants g SET reward_snapshot = p.reward, title_snapshot = p.title, stackable_snapshot = p.stackable, locked_entitlement = TRUE
      FROM sorae_gift_programs p WHERE g.gift_program_id = p.id
    SQL
    add_index :sorae_gift_grants, [:gift_program_id, :session_key], name: "idx_sorae_gift_session"
  end
  def down
    raise ActiveRecord::IrreversibleMigration, "Preserve gift ledger and delivery history."
  end
end
