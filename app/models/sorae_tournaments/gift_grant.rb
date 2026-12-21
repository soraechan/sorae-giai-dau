# frozen_string_literal: true
module ::SoraeTournaments
  class GiftGrant < ::ActiveRecord::Base
    self.table_name = "sorae_gift_grants"
    belongs_to :gift_program, class_name: "SoraeTournaments::GiftProgram"
    belongs_to :weighing, class_name: "SoraeTournaments::Weighing"
  end
end
