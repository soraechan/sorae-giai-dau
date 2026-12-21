# frozen_string_literal: true

module ::SoraeTournaments
  class Registration < ::ActiveRecord::Base
    self.table_name = "sorae_tournament_registrations"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    belongs_to :user, class_name: "::User", optional: true

    validates :user_id, presence: true, uniqueness: { scope: :tournament_id }
    validates :status, inclusion: { in: %w[pending approved rejected withdrawn] }
    validates :seat, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 500 }, allow_nil: true
    validates :weight_grams, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 1_000_000 }, allow_nil: true
    validates :fish_count, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 100_000 }, allow_nil: true
  end
end
