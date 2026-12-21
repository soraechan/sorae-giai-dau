# frozen_string_literal: true

class AddSoraeTournamentPublicSlugs < ActiveRecord::Migration[7.2]
  def up
    add_column :sorae_tournaments, :public_slug, :string, limit: 260
    add_column :sorae_tournaments, :suppress_legacy_pond_logo, :boolean, null: false, default: false
    add_index :sorae_tournaments, :public_slug, unique: true
    events = Class.new(ActiveRecord::Base) { self.table_name = "sorae_tournaments" }
    ponds = Class.new(ActiveRecord::Base) { self.table_name = "sorae_fishing_ponds" }
    events.reset_column_information
    ponds.reset_column_information
    events.find_each do |event|
      pond = event.pond_id ? ponds.find_by(id: event.pond_id) : nil
      name = pond&.name.presence || event.pond_name
      address = pond&.address.presence || event.address
      date = event.starts_at.in_time_zone("Asia/Ho_Chi_Minh").strftime("%d-%m-%Y")
      base = [name, event.title].map { |v| v.to_s.tr("đĐ", "dD").parameterize.gsub(/_+/, "-").gsub(/-+/, "-").sub(/\A-+/, "").sub(/-+\z/, "") }.reject(&:blank?).join("-")
      base = base.delete_suffix("-#{date}")
      base = base[0, 230].sub(/-+\z/, "").presence || "giai-dau"
      base = "#{base}-#{date}"
      candidate = base
      suffix = 1
      while events.exists?(public_slug: candidate)
        suffix += 1
        candidate = "#{base}-#{suffix}"
      end
      event.update_columns(public_slug: candidate, pond_name: name, address: address)
    end
    change_column_null :sorae_tournaments, :public_slug, false
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Keep public tournament links."
  end
end
