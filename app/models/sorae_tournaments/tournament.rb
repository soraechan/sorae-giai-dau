# frozen_string_literal: true

module ::SoraeTournaments
  class Tournament < ::ActiveRecord::Base
    self.table_name = "sorae_tournaments"

    STATUSES = %w[open closed running finished cancelled].freeze
    belongs_to :pond, class_name: "SoraeTournaments::Pond", optional: true
    belongs_to :owner, class_name: "::User", optional: true
    has_many :registrations, class_name: "SoraeTournaments::Registration", foreign_key: :tournament_id, dependent: :destroy

    has_many :weighings, class_name: "SoraeTournaments::Weighing", foreign_key: :tournament_id, dependent: :destroy

    has_many :seat_assignments, class_name: "SoraeTournaments::Seat", foreign_key: :tournament_id, dependent: :destroy
    has_many :seat_events, class_name: "SoraeTournaments::SeatEvent", foreign_key: :tournament_id, dependent: :destroy

    has_many :media_items, class_name: "SoraeTournaments::Media", foreign_key: :tournament_id, dependent: :destroy
    validates :seat_warning_minutes, numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 180 }

    validates :mode, inclusion: { in: %w[registered live] }
    validates :award_mode, inclusion: { in: %w[both biggest smallest] }
    validates :manual_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :min_weight_grams, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 1_000_000 }
    validates :fee_text, length: { maximum: 2000 }
    validates :award_biggest, :award_smallest, length: { maximum: 250 }
    validates :qualifying_species, length: { maximum: 80 }
    validate :manual_count_within_capacity

    def live?
      mode == "live"
    end

    validates :owner_id, :starts_at, :ends_at, presence: true
    validates :title, :pond_name, presence: true, length: { maximum: 140 }
    validates :address, presence: true, length: { maximum: 250 }
    validates :fishing_type, presence: true, length: { maximum: 80 }
    validates :rules, presence: true, length: { maximum: 10_000 }
    validates :prizes, length: { maximum: 5_000 }
    validates :capacity, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 500 }
    validates :fee_vnd, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 100_000_000 }
    validates :status, inclusion: { in: STATUSES }
    validate :dates_in_order

    def approved
      registrations.where(status: "approved")
    end

    def registration_open?
      !live? && status == "open" && starts_at.future?
    end

    private

    def manual_count_within_capacity
      if manual_count && capacity && manual_count > capacity
        errors.add(:manual_count, "không được vượt số ô câu")
      end
    end

    def dates_in_order
      if starts_at && ends_at && ends_at <= starts_at
        errors.add(:ends_at, "phải sau thời gian bắt đầu")
      end
    end
  end
end
