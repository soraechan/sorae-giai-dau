# frozen_string_literal: true

module ::SoraeTournaments
  class Tournament < ::ActiveRecord::Base
    self.table_name = "sorae_tournaments"

    STATUSES = %w[open closed running settling finished cancelled].freeze
    scope :visible, -> { where(deleted_at: nil) }
    scope :trashed, -> { where.not(deleted_at: nil) }

    def schedule_editable?
      STATUSES.include?(status)
    end
    belongs_to :pond, class_name: "SoraeTournaments::Pond", optional: true
    belongs_to :owner, class_name: "::User", optional: true
    has_many :operators, class_name: "SoraeTournaments::Operator", foreign_key: :tournament_id, dependent: :destroy
    has_many :registrations, class_name: "SoraeTournaments::Registration", foreign_key: :tournament_id, dependent: :destroy

    has_many :bulk_weights, class_name: "SoraeTournaments::BulkWeight", foreign_key: :tournament_id, dependent: :destroy
    has_many :weighings, class_name: "SoraeTournaments::Weighing", foreign_key: :tournament_id, dependent: :destroy

    has_many :seat_assignments, class_name: "SoraeTournaments::Seat", foreign_key: :tournament_id, dependent: :destroy
    has_many :seat_events, class_name: "SoraeTournaments::SeatEvent", foreign_key: :tournament_id, dependent: :destroy

    has_many :gift_programs, class_name: "SoraeTournaments::GiftProgram", foreign_key: :tournament_id, dependent: :destroy
    validates :program_kind, inclusion: { in: %w[tournament event daily] }
    def competition?
      program_kind == "tournament"
    end
    has_many :change_logs, class_name: "SoraeTournaments::ChangeLog", foreign_key: :tournament_id, dependent: :destroy
    has_many :upload_references, as: :target, dependent: :destroy
    has_many :media_items, class_name: "SoraeTournaments::Media", foreign_key: :tournament_id, dependent: :destroy
    validates :seat_warning_minutes, numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 180 }

    validates :recording_mode, inclusion: { in: %w[weight count flexible] }
    validates :mode, inclusion: { in: %w[registered live] }
    validates :award_mode, inclusion: { in: %w[both biggest smallest] }
    validates :manual_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :min_weight_grams, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 1_000_000 }
    validates :fee_text, length: { maximum: 2000 }
    validates :award_biggest, :award_smallest, length: { maximum: 250 }
    validates :qualifying_species, length: { maximum: 80 }
    validate :manual_count_within_capacity

    def live?
      mode == "live"
    end

    validates :owner_id, :starts_at, :ends_at, presence: true
    validates :title, :pond_name, presence: true, length: { maximum: 140 }
    validates :address, presence: true, length: { maximum: 250 }
    validates :fishing_type, presence: true, length: { maximum: 80 }
    validates :rules, presence: true, length: { maximum: 10_000 }
    validates :prizes, length: { maximum: 5_000 }
    validates :capacity, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 500 }
    validates :fee_vnd, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 100_000_000 }
    validates :status, inclusion: { in: STATUSES }
    before_destroy :prevent_safe_hold_delete
    before_validation :assign_public_slug, on: :create
    validates :public_slug, presence: true, uniqueness: true, length: { maximum: 260 }, format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)+\z/ }
    validate :dates_in_order

    def approved
      registrations.where(status: "approved")
    end

    def registration_open?
      !live? && status == "open" && starts_at.future?
    end

    # Keep inline native-editor uploads alive through Discourse's orphan cleanup.
    # The uploader returns a public CDN URL with a SHA1 filename. Never attach a
    # secure upload or an unrelated digest mentioned only in ordinary prose.
    after_save :sync_editor_uploads, if: -> {
      saved_change_to_rules? || saved_change_to_prizes? || saved_change_to_rules_markdown? || saved_change_to_prizes_markdown?
    }

    private

    def prevent_safe_hold_delete
      if safe_hold
        errors.add(:base, "SORAE SAFE: Dữ liệu đang được lưu giữ.")
        throw(:abort)
      end
    end

    def sync_editor_uploads
      raw = [rules_markdown ? rules : nil, prizes_markdown ? prizes : nil].compact.join("\n")
      short_refs = raw.scan(%r{upload://[a-zA-Z0-9]+(?:\.[a-zA-Z0-9_-]+)?})
      short_digests = short_refs.filter_map { |ref| ::Upload.sha1_from_short_url(ref) }.uniq
      digests = (raw.scan(/\b[0-9a-f]{40}\b/i) + short_digests).uniq
      ids = ::Upload.where(sha1: digests).filter_map do |upload|
        next if upload.secure?
        url = Discourse.store.cdn_url(upload.url)
        upload.id if short_digests.include?(upload.sha1) || raw.include?(url) || raw.include?(upload.url)
      end
      ::UploadReference.ensure_exist!(upload_ids: ids, target: self)
    end

    def assign_public_slug
      return if public_slug.present? || starts_at.blank?
      date = starts_at.in_time_zone("Asia/Ho_Chi_Minh").strftime("%d-%m-%Y")
      base = [pond_name, title].map { |v| v.to_s.tr("đĐ", "dD").parameterize.gsub(/_+/, "-").gsub(/-+/, "-").sub(/\A-+/, "").sub(/-+\z/, "") }.reject(&:blank?).join("-")
      base = base.delete_suffix("-#{date}")
      base = base[0, 230].sub(/-+\z/, "").presence || "giai-dau"
      base = "#{base}-#{date}"
      candidate = base
      suffix = 1
      while self.class.exists?(public_slug: candidate)
        suffix += 1
        candidate = "#{base}-#{suffix}"
      end
      self.public_slug = candidate
    end

    def manual_count_within_capacity
      if manual_count && capacity && manual_count > capacity
        errors.add(:manual_count, "không được vượt số ô câu")
      end
    end

    def dates_in_order
      if starts_at && ends_at && ends_at <= starts_at
        errors.add(:ends_at, "phải sau thời gian bắt đầu")
      end
    end
  end
end
