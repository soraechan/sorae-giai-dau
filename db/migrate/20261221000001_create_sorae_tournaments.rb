# frozen_string_literal: true

class CreateSoraeTournaments < ActiveRecord::Migration[7.2]
  def change
    create_table :sorae_tournaments do |t|
      t.integer :owner_id, null: false
      t.string :title, limit: 140, null: false
      t.string :pond_name, limit: 140, null: false
      t.string :address, limit: 250, null: false
      t.string :fishing_type, limit: 80, null: false
      t.datetime :starts_at, null: false
      t.datetime :ends_at, null: false
      t.integer :fee_vnd, null: false, default: 0
      t.integer :capacity, null: false
      t.text :rules, null: false
      t.text :prizes, null: false, default: ""
      t.string :status, null: false, default: "open"
      t.datetime :drawn_at
      t.datetime :published_at
      t.timestamps
    end
    add_index :sorae_tournaments, :owner_id
    add_index :sorae_tournaments, [:status, :starts_at]
    add_check_constraint :sorae_tournaments, "capacity BETWEEN 1 AND 500", name: "sorae_capacity_valid"
    add_check_constraint :sorae_tournaments, "fee_vnd >= 0", name: "sorae_fee_valid"
    add_check_constraint :sorae_tournaments, "ends_at > starts_at", name: "sorae_dates_valid"

    create_table :sorae_tournament_registrations do |t|
      t.bigint :tournament_id, null: false
      t.integer :user_id, null: false
      t.string :status, null: false, default: "pending"
      t.integer :seat
      t.integer :weight_grams
      t.integer :fish_count
      t.timestamps
    end
    add_foreign_key :sorae_tournament_registrations, :sorae_tournaments, column: :tournament_id, on_delete: :cascade
    add_index :sorae_tournament_registrations, [:tournament_id, :user_id], unique: true, name: "idx_sorae_registration_user"
    add_index :sorae_tournament_registrations, [:tournament_id, :seat], unique: true, where: "seat IS NOT NULL", name: "idx_sorae_registration_seat"
    add_index :sorae_tournament_registrations, [:tournament_id, :status], name: "idx_sorae_registration_status"
    add_check_constraint :sorae_tournament_registrations, "seat IS NULL OR seat > 0", name: "sorae_seat_valid"
    add_check_constraint :sorae_tournament_registrations, "weight_grams IS NULL OR weight_grams >= 0", name: "sorae_weight_valid"
    add_check_constraint :sorae_tournament_registrations, "fish_count IS NULL OR fish_count >= 0", name: "sorae_count_valid"
  end
end
