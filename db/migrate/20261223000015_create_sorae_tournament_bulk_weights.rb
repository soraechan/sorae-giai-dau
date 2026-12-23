# frozen_string_literal: true

class CreateSoraeTournamentBulkWeights < ActiveRecord::Migration[7.2]
  def change
    create_table :sorae_tournament_bulk_weights do |t|
      t.references :tournament, null: false, foreign_key: { to_table: :sorae_tournaments, on_delete: :cascade }
      t.integer :seat, null: false
      t.jsonb :fish_ids, null: false, default: []
      t.bigint :weight_grams, null: false
      t.bigint :residual_grams, null: false
      t.datetime :weighed_at, null: false
      t.bigint :actor_id, null: false
      t.string :request_key, null: false, limit: 64
      t.datetime :voided_at
      t.bigint :voided_by_id
      t.string :void_reason, limit: 200
      t.timestamps
    end
    add_index :sorae_tournament_bulk_weights, [:tournament_id, :request_key], unique: true, name: "idx_sorae_bulk_weight_request"
  end
end
