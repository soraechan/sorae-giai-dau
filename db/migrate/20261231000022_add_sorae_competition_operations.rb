# frozen_string_literal: true
class AddSoraeCompetitionOperations < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_tournaments, :excluded_seats, :jsonb, default: [], null: false
    add_column :sorae_tournaments, :award_deliveries, :jsonb, default: {}, null: false
    add_column :sorae_tournament_weighings, :review_status, :string, default: "automatic", null: false
    add_column :sorae_tournament_weighings, :review_reason, :string, limit: 200
    add_column :sorae_tournament_weighings, :reviewed_by_id, :integer
    add_column :sorae_tournament_weighings, :reviewed_at, :datetime
    create_table :sorae_tournament_entries do |t|
      t.references :tournament, null: false, index: true
      t.string :name, limit: 120, null: false
      t.string :phone, limit: 40
      t.integer :sessions, default: 1, null: false
      t.bigint :deposit, default: 0, null: false
      t.string :payment_status, default: "unpaid", null: false
      t.string :attendance, default: "waiting", null: false
      t.integer :seat
      t.datetime :checked_in_at
      t.datetime :received_at
      t.bigint :manager_visit_id
      t.timestamps
    end
    add_index :sorae_tournament_entries, [:tournament_id, :seat], unique: true, where: "seat IS NOT NULL", name: "idx_sorae_entry_drawn_seat"
    add_foreign_key :sorae_tournament_entries, :sorae_tournaments, column: :tournament_id, on_delete: :cascade
  end
end
