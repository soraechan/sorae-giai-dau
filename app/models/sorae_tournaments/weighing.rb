# frozen_string_literal: true

module ::SoraeTournaments
  class Weighing < ::ActiveRecord::Base
    self.table_name = "sorae_tournament_weighings"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    belongs_to :photo_upload, class_name: "::Upload", optional: true
    has_many :upload_references, as: :target, dependent: :destroy

    validates :seat, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 500 }
    validates :weight_grams, allow_nil: true, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 1_000_000 }
    validates :species, presence: true, length: { maximum: 80 }
    validates :weighed_at, :verified_by_id, presence: true
    validates :weigh_note, length: { maximum: 250 }
    validates :void_reason, length: { maximum: 200 }

    validates :review_status, inclusion: { in: %w[automatic valid pending invalid] }
    validates :review_reason, length: { maximum: 200 }

    scope :valid_records, -> { where(voided_at: nil) }
    scope :eligible, -> { valid_records.where(qualified: true) }

    # The manager can attest to a window without inventing an exact catch time.
    def confirmed_window?
      catch_confirmed_from.present? && catch_confirmed_until.present?
    end

    def within_catch_window?(start_at, end_at)
      if confirmed_window?
        catch_confirmed_from >= start_at && catch_confirmed_until <= end_at
      else
        (caught_at || weighed_at).between?(start_at, end_at)
      end
    end

    after_save do
      if saved_change_to_photo_upload_id?
        ::UploadReference.ensure_exist!(upload_ids: [photo_upload_id].compact, target: self)
      end
    end
  end
end
