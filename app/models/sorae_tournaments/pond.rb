# frozen_string_literal: true

module ::SoraeTournaments
  class Pond < ::ActiveRecord::Base
    self.table_name = "sorae_fishing_ponds"
    belongs_to :owner, class_name: "::User", optional: true
    belongs_to :logo_upload, class_name: "::Upload", optional: true
    has_many :tournaments, class_name: "SoraeTournaments::Tournament", foreign_key: :pond_id
    has_many :upload_references, as: :target, dependent: :destroy
    validates :owner_id, presence: true
    validates :name, presence: true, length: { maximum: 140 }
    validates :address, presence: true, length: { maximum: 250 }
    validates :description, length: { maximum: 1000 }
    validates :slug, presence: true, uniqueness: true, length: { maximum: 180 }, format: { with: /\Aho-cau-[a-z0-9]+(?:-[a-z0-9]+)*\z/ }

    def manager_archived?
      defined?(::SoraeManager::Profile) &&
        ActiveRecord::Base.connection.data_source_exists?("sorae_manager_profiles") &&
        ::SoraeManager::Profile.where(pond_id: id).where.not(archived_at: nil).exists?
    end

    after_save do
      if saved_change_to_logo_upload_id?
        ::UploadReference.ensure_exist!(upload_ids: [logo_upload_id].compact, target: self)
        upload_references.where.not(upload_id: logo_upload_id).destroy_all
      end
    end
  end
end
