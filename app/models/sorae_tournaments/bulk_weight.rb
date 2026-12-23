# frozen_string_literal: true

module ::SoraeTournaments
  class BulkWeight < ::ActiveRecord::Base
    self.table_name = "sorae_tournament_bulk_weights"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    scope :valid_records, -> { where(voided_at: nil) }
    validates :seat, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 500 }
    validates :weight_grams, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 1_000_000 }
    validates :residual_grams, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :fish_ids, :weighed_at, :actor_id, :request_key, presence: true

    # Never estimate individual weights; only retain the unallocated weight.
    def self.residual_for(total, individual_weights)
      residual = total - individual_weights.compact.sum
      missing = individual_weights.count(nil)
      if residual.negative? || (missing.positive? && residual <= 0) || (missing.zero? && residual != 0)
        raise ArgumentError, "Tổng cân không khớp trọng lượng từng con. Hãy kiểm tra hoặc hủy lượt cân tổng rồi cân lại."
      end
      residual
    end
  end
end
