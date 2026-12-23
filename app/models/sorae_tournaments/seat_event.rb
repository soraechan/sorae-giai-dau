# frozen_string_literal: true

module ::SoraeTournaments
  class SeatEvent < ::ActiveRecord::Base
    self.table_name = "sorae_tournament_seat_events"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    belongs_to :actor, class_name: "::User", optional: true
    validates :action, inclusion: { in: %w[check_in move check_out edit_session extend_session new_session reserve unreserve move_reservation supplement] }
    validates :actor_id, presence: true
    validates :seat, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 500 }
    validates :target_seat, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 500 }, allow_nil: true
    validates :angler_label, length: { maximum: 50 }
  end
end
