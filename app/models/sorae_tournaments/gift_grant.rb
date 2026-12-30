# frozen_string_literal: true
module ::SoraeTournaments
  class GiftGrant < ::ActiveRecord::Base
    self.table_name = "sorae_gift_grants"
    belongs_to :gift_program, class_name: "SoraeTournaments::GiftProgram"
    belongs_to :weighing, class_name: "SoraeTournaments::Weighing", optional: true
    scope :active, -> { where(revoked_at: nil) }
    validates :weighing, presence: true, unless: :manual_adjustment?
    def reward_label
      reward_snapshot.presence || gift_program.reward
    end
    def title_label
      title_snapshot.presence || gift_program.title
    end
  end
end
