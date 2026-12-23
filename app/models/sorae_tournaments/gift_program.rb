# frozen_string_literal: true
module ::SoraeTournaments
  class GiftProgram < ::ActiveRecord::Base
    self.table_name = "sorae_gift_programs"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    belongs_to :photo_upload, class_name: "::Upload", optional: true
    has_many :upload_references, as: :target, dependent: :destroy
    after_save do
      if saved_change_to_photo_upload_id?
        ::UploadReference.ensure_exist!(upload_ids: [photo_upload_id].compact, target: self)
        upload_references.where.not(upload_id: photo_upload_id).destroy_all
      end
    end
    has_many :grants, class_name: "SoraeTournaments::GiftGrant", foreign_key: :gift_program_id, dependent: :destroy
    validates :title, :reward, :starts_at, :ends_at, presence: true
    validates :title, length: { maximum: 100 }
    validates :reward, length: { maximum: 200 }
    validates :species, length: { maximum: 80 }
    validates :stock, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 10000 }, allow_nil: true
    validates :seat_limit, numericality: { only_integer: true, in: 1..3000 }, allow_nil: true
    validates :fish_per_gift, numericality: { only_integer: true, in: 1..3000 }
    validates :min_weight_grams, numericality: { only_integer: true, in: 0..1000000 }
    def paused?
      pause_windows.last.present? && pause_windows.last["until"].nil?
    end

    # Confirmed windows without an exact time qualify only if the entire window
    # is outside all pauses. Exact catches at resume are eligible again.
    def allows_catch?(record)
      first = record.confirmed_window? ? record.catch_confirmed_from : (record.caught_at || record.weighed_at)
      last = record.confirmed_window? ? record.catch_confirmed_until : first
      pause_windows.none? do |window|
        start = Time.iso8601(window.fetch("from"))
        finish = window["until"] && Time.iso8601(window["until"])
        (last > start || (last == start && first == last)) && (finish.nil? || first < finish)
      end
    end

    validate do
      errors.add(:ends_at, "phải sau giờ bắt đầu") if starts_at && ends_at && ends_at <= starts_at
    end
  end
end
