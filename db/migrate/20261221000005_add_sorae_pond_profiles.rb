# frozen_string_literal: true

class AddSoraePondProfiles < ActiveRecord::Migration[7.2]
  def up
    create_table :sorae_fishing_ponds do |t|
      t.integer :owner_id, null: false
      t.string :name, null: false, limit: 140
      t.string :slug, null: false, limit: 180
      t.string :address, null: false, limit: 250
      t.text :description
      t.integer :logo_upload_id
      t.timestamps
    end
    add_index :sorae_fishing_ponds, :slug, unique: true
    add_index :sorae_fishing_ponds, :owner_id
    add_reference :sorae_tournaments, :pond, type: :bigint, index: true, foreign_key: { to_table: :sorae_fishing_ponds, on_delete: :nullify }

    # Import each legacy owner's ponds without merging unrelated owners.
    event = Class.new(ActiveRecord::Base) { self.table_name = "sorae_tournaments" }
    pond = Class.new(ActiveRecord::Base) { self.table_name = "sorae_fishing_ponds" }
    event.reset_column_information
    pond.reset_column_information
    profiles = {}
    event.order(:id).find_each do |t|
      next if t.owner_id.nil? || t.pond_name.blank?
      key = [t.owner_id, t.pond_name.strip.downcase]
      profile = profiles[key]
      unless profile
        base = t.pond_name.tr("đĐ", "dD").parameterize[0, 145].sub(/-+\z/, "").presence || "ho-cau"
        base = "ho-cau-#{base}" unless base.start_with?("ho-cau-")
        base = "ho-cau-#{t.owner_id}" if base == "ho-cau"
        slug = base
        number = 1
        while pond.exists?(slug: slug)
          number += 1
          slug = "#{base}-#{number}"
        end
        profile = pond.create!(owner_id: t.owner_id, name: t.pond_name, slug: slug, address: t.address)
        profiles[key] = profile
      end
      t.update_columns(pond_id: profile.id)
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Keep fishing pond profile associations."
  end
end
