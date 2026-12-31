# frozen_string_literal: true
module ::SoraeTournaments
  class Entry < ::ActiveRecord::Base
    self.table_name = "sorae_tournament_entries"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    validates :entry_number, numericality: { only_integer: true, greater_than: 0 }
    validates :group_name, length: { maximum: 120 }
    validates :name, presence: true, length: { maximum: 120 }
    validates :phone, length: { maximum: 40 }
    validates :sessions, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 20 }
    validates :deposit, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 100_000_000 }
    validates :fee_due, :recorded_paid, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 100_000_000 }, allow_nil: true
    validates :payment_status, inclusion: { in: %w[unpaid deposit paid] }
    validates :attendance, inclusion: { in: %w[waiting arrived absent] }
    validates :seat, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 500 }, allow_nil: true

    # Called under the tournament lock after receiving a real visit. Drawn
    # seats are not automatically occupied; the existing check-in still applies.
    def self.mark_received!(tournament, seat, label, visit_id: nil)
      entry = tournament.entries.find_by(seat: seat, received_at: nil)
      return unless entry
      raise ArgumentError, "Ô đã bốc cho #{entry.name}. Hãy nhận đúng tên hoặc sửa số ô trong danh sách trước." unless label.to_s.strip.unicode_normalize(:nfc).downcase == entry.name.strip.unicode_normalize(:nfc).downcase
      entry.update!(received_at: Time.current, manager_visit_id: visit_id)
    end
  end
end
