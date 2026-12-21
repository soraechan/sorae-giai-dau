# frozen_string_literal: true

module ::SoraeTournaments
  class Seat < ::ActiveRecord::Base
    self.table_name = "sorae_tournament_seats"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    validates :seat, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 500 }, uniqueness: { scope: :tournament_id }
    validates :angler_label, length: { maximum: 50 }
    validates :updated_by_id, presence: true
    validates :reservation_name, length: { maximum: 100 }
    validates :reservation_note, length: { maximum: 250 }
    scope :booked, -> { where("occupied OR reserved") }
    scope :occupied, -> { where(occupied: true) }
  end
end
