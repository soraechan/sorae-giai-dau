# frozen_string_literal: true
class AddSoraeConfirmedAutoAwards < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_tournaments, :confirmed_auto_awards, :jsonb, null: false, default: {}
  end
end
