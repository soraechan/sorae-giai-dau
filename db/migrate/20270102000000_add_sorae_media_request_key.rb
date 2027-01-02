# frozen_string_literal: true
class AddSoraeMediaRequestKey < ActiveRecord::Migration[7.2]
  def change
    add_column :sorae_tournament_media, :request_key, :string, limit: 64
    add_index :sorae_tournament_media, [:tournament_id, :request_key], unique: true,
      where: "request_key IS NOT NULL", name: "index_sorae_media_on_tournament_request"
  end
end
