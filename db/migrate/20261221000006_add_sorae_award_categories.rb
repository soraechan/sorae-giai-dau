# frozen_string_literal: true

class AddSoraeAwardCategories < ActiveRecord::Migration[7.2]
  def change
    # NULL deliberately retains the original two-award format for older events.
    add_column :sorae_tournaments, :award_categories, :jsonb
    add_column :sorae_tournaments, :manual_award_results, :jsonb, null: false, default: {}
  end
end
