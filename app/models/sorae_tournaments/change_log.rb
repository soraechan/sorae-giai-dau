# frozen_string_literal: true

module ::SoraeTournaments
  class ChangeLog < ::ActiveRecord::Base
    self.table_name = "sorae_tournament_change_logs"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    belongs_to :actor, class_name: "::User", optional: true
    validates :actor_id, :action, presence: true
    validates :reason, length: { maximum: 200 }
  end
end
