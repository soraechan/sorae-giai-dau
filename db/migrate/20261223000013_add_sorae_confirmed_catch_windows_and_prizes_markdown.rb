# frozen_string_literal: true

class AddSoraeConfirmedCatchWindowsAndPrizesMarkdown < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_tournaments, :prizes_markdown, :boolean, null: false, default: false
    add_column :sorae_tournament_weighings, :catch_confirmed_from, :datetime
    add_column :sorae_tournament_weighings, :catch_confirmed_until, :datetime
    add_check_constraint :sorae_tournament_weighings,
      "(catch_confirmed_from IS NULL AND catch_confirmed_until IS NULL) OR (catch_confirmed_from IS NOT NULL AND catch_confirmed_until IS NOT NULL AND catch_confirmed_from <= catch_confirmed_until AND catch_confirmed_until <= weighed_at AND caught_at IS NULL)",
      name: "sorae_confirmed_catch_window_valid"
  end
end
