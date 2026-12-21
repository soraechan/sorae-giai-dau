# frozen_string_literal: true

class AddSoraeTournamentTrash < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_tournaments, :deleted_at, :datetime
    add_column :sorae_tournaments, :deleted_by_id, :integer
    add_index :sorae_tournaments, :deleted_at
  end
end
