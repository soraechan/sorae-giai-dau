# frozen_string_literal: true

module ::SoraeTournaments
  class Operator < ::ActiveRecord::Base
    self.table_name = "sorae_tournament_operators"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    belongs_to :user, class_name: "::User"
    validates :granted_by_id, presence: true
    validates :user_id, uniqueness: { scope: :tournament_id }
  end
end
