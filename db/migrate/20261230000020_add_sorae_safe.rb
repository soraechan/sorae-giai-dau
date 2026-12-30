# frozen_string_literal: true
class AddSoraeSafe < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_tournaments, :safe_state, :string, null: false, default: "draft"
    add_column :sorae_tournaments, :safe_revision, :integer, null: false, default: 0
    add_column :sorae_tournaments, :safe_declaration, :jsonb, null: false, default: {}
    add_column :sorae_tournaments, :safe_digest, :string
    add_column :sorae_tournaments, :safe_reason, :text
    add_column :sorae_tournaments, :safe_hold, :boolean, default: false, null: false
    add_index :sorae_tournaments, :safe_state
    create_table :sorae_safe_audits do |t|
      t.bigint :tournament_id
      t.bigint :pond_id
      t.bigint :actor_id, null: false
      t.string :operation, null: false
      t.text :reason
      t.jsonb :details, default: {}, null: false
      t.datetime :created_at, null: false
    end
    add_index :sorae_safe_audits, [:tournament_id, :id]
    add_index :sorae_safe_audits, [:operation, :id]
    create_table :sorae_safe_restrictions do |t|
      t.bigint :user_id, null: false
      t.boolean :revoked, default: false, null: false
      t.text :reason
      t.timestamps
    end
    add_index :sorae_safe_restrictions, :user_id, unique: true
  end
end
