# frozen_string_literal: true

module ::SoraeTournaments
  class Tournament < ::ActiveRecord::Base
    self.table_name = "sorae_tournaments"

    STATUSES = %w[open closed running finished cancelled].freeze
    belongs_to :owner, class_name: "::User", optional: true
    has_many :registrations, class_name: "SoraeTournaments::Registration", foreign_key: :tournament_id, dependent: :destroy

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
      status == "open" && starts_at.future?
    end

    private

    def dates_in_order
      if starts_at && ends_at && ends_at <= starts_at
        errors.add(:ends_at, "phải sau thời gian bắt đầu")
      end
    end
  end
end
