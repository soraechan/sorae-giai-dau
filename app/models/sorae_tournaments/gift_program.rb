# frozen_string_literal: true
module ::SoraeTournaments
  class GiftProgram < ::ActiveRecord::Base
    self.table_name = "sorae_gift_programs"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    belongs_to :photo_upload, class_name: "::Upload", optional: true
    has_many :upload_references, as: :target, dependent: :destroy
    after_save do
      if saved_change_to_photo_upload_id?
        ::UploadReference.ensure_exist!(upload_ids: [photo_upload_id].compact, target: self)
        upload_references.where.not(upload_id: photo_upload_id).destroy_all
      end
    end
    has_many :grants, class_name: "SoraeTournaments::GiftGrant", foreign_key: :gift_program_id, dependent: :destroy
    validates :title, :reward, :starts_at, :ends_at, presence: true
    validates :title, length: { maximum: 100 }
    validates :reward, length: { maximum: 200 }
    validates :species, length: { maximum: 80 }
    validates :stock, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 10000 }, allow_nil: true
    validates :seat_limit, numericality: { only_integer: true, in: 1..3000 }, allow_nil: true
    validates :fish_per_gift, numericality: { only_integer: true, in: 1..3000 }
    validates :min_weight_grams, numericality: { only_integer: true, in: 0..1000000 }
    RULE_FIELDS = %w[title reward starts_at ends_at species min_weight_grams fish_per_gift seat_limit manual stackable].freeze

    def current_rule
      attributes.slice(*RULE_FIELDS).merge("starts_at" => starts_at.iso8601(6), "ends_at" => ends_at.iso8601(6)).merge("from" => effective_from&.iso8601(6), "until" => nil)
    end

    def revise!(attrs, now)
      if persisted? && (now >= starts_at || grants.exists? || effective_from.present?) && RULE_FIELDS.any? { |key| attrs[key.to_sym] != public_send(key) }
        raise ArgumentError, "Đã đạt giới hạn lịch sử điều chỉnh." if rule_history.size >= 500
        # Existing entitlements retain their original reward, even when not delivered.
        grants.active.where(delivered_at: nil).update_all(locked_entitlement: true)
        update!(attrs.merge(rule_history: rule_history + [current_rule.merge("until" => now.iso8601(6))], effective_from: now))
      else
        update!(attrs)
      end
    end

    def rule_for(record)
      first = record.confirmed_window? ? record.catch_confirmed_from : (record.caught_at || record.weighed_at)
      last = record.confirmed_window? ? record.catch_confirmed_until : first
      (rule_history + [current_rule]).find do |rule|
        from = rule["from"] && Time.iso8601(rule["from"].to_s)
        finish = rule["until"] && Time.iso8601(rule["until"].to_s)
        (!from || first >= from) && (!finish || last < finish)
      end
    end

    def paused?
      pause_windows.last.present? && pause_windows.last["until"].nil?
    end

    # Confirmed windows without an exact time qualify only if the entire window
    # is outside all pauses. Exact catches at resume are eligible again.
    def allows_catch?(record)
      first = record.confirmed_window? ? record.catch_confirmed_from : (record.caught_at || record.weighed_at)
      last = record.confirmed_window? ? record.catch_confirmed_until : first
      pause_windows.none? do |window|
        start = Time.iso8601(window.fetch("from"))
        finish = window["until"] && Time.iso8601(window["until"])
        (last > start || (last == start && first == last)) && (finish.nil? || first < finish)
      end
    end

    validate do
      errors.add(:ends_at, "phải sau giờ bắt đầu") if starts_at && ends_at && ends_at <= starts_at
    end
  end
end
