# frozen_string_literal: true
class AddSoraeManagerLinks < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_tournaments, :manager_managed, :boolean, default: false, null: false
    add_column :sorae_tournament_weighings, :manager_visit_id, :bigint
    add_index :sorae_tournament_weighings, :manager_visit_id
  end
end
