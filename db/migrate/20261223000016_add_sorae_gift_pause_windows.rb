# frozen_string_literal: true
class AddSoraeGiftPauseWindows < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_gift_programs, :pause_windows, :jsonb, null: false, default: []
    add_column :sorae_gift_programs, :permanently_stopped, :boolean, null: false, default: false
    reversible do |dir|
      dir.up do
        # Preserve the computation of already published legacy awards.
        # Active events switch to explicit manual confirmation once, not on every read.
        execute <<~SQL
          UPDATE sorae_tournaments AS t
          SET award_categories = (
            SELECT jsonb_agg(
              CASE WHEN item->>'kind' IN ('total','first','last') AND NOT (item ? 'decision_mode')
                THEN item || jsonb_build_object('decision_mode', CASE WHEN t.status = 'finished' THEN 'automatic' ELSE 'manual' END)
                ELSE item END ORDER BY ord)
            FROM jsonb_array_elements(t.award_categories) WITH ORDINALITY AS categories(item, ord)
          )
          WHERE jsonb_typeof(t.award_categories) = 'array'
            AND EXISTS (SELECT 1 FROM jsonb_array_elements(t.award_categories) AS cat(item)
                        WHERE item->>'kind' IN ('total','first','last') AND NOT (item ? 'decision_mode'))
        SQL
      end
    end
  end
end
