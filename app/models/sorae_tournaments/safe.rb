# frozen_string_literal: true
require "digest"
require "json"

module ::SoraeTournaments
  module Safe
    VERSION = "2027.1"
    STATES = %w[draft pending changes rejected approved suspended].freeze
    FIELDS = %w[owner_id pond_id title pond_name address fishing_type program_kind mode starts_at ends_at capacity fee_vnd fee_text rules rules_blocks rules_markdown prizes prizes_markdown award_biggest award_smallest award_mode award_categories qualifying_species min_weight_grams one_award_per_seat recording_mode photo_required].freeze
    GIFT_FIELDS = %w[id title reward starts_at ends_at stock species min_weight_grams fish_per_gift seat_limit manual stackable photo_upload_id].freeze
    MESSAGE = "SORAE SAFE: Chương trình chưa được duyệt hoặc đang bị tạm dừng. Vui lòng vào hồ sơ kiểm duyệt."
    class Error < StandardError; end

    def self.check!(condition, message = MESSAGE)
      raise Error, message unless condition
    end

    def self.revoked?(id)
      SafeRestriction.exists?(user_id: id, revoked: true)
    end

    def self.public_scope(scope)
      return scope.none if SiteSetting.sorae_safe_paused
      scope.where(safe_state: "approved").where.not(owner_id: SafeRestriction.where(revoked: true).select(:user_id))
    end

    def self.finance(t)
      row = if defined?(::SoraeManager::ProgramFinance) && defined?(::SoraeManager::Profile) && ::SoraeManager::Profile.table_exists? && ::SoraeManager::ProgramFinance.table_exists?
        profile = ::SoraeManager::Profile.find_by(pond_id: t.pond_id)
        profile && ::SoraeManager::ProgramFinance.find_by(profile_id: profile.id, tournament_id: t.id)
      end
      { "fee_mode" => row&.fee_mode || "base", "surcharge" => row&.surcharge || 0, "budget" => row&.budget || 0 }
    end

    def self.snapshot(t)
      # Remove operational confirmation modes: confirming a result is not a change of prize.
      fields = t.attributes.slice(*FIELDS)
      fields["award_categories"] = Array(fields["award_categories"]).map { |row| row.except("decision_mode") }
      fields["gifts"] = t.gift_programs.order(:id).map { |g| g.attributes.slice(*GIFT_FIELDS) }
      fields["media"] = t.media_items.where(kind: %w[rule_photo prize_photo]).order(:id).pluck(:kind, :award_key, :upload_id)
      fields["spontaneous"] = Array(t.spontaneous_gifts).map { |g| g.slice("id", "seat", "title", "kind", "value", "sponsor", "public_value") }
      fields["finance"] = finance(t)
      fields
    end

    def self.digest(t)
      Digest::SHA256.hexdigest(snapshot(t).to_json)
    end

    def self.allowed?(t)
      t.safe_state == "approved" && !SiteSetting.sorae_safe_paused && !revoked?(t.owner_id) &&
        t.safe_declaration["version"] == VERSION && t.safe_digest.present?
    end

    def self.guard!(t)
      check!(allowed?(t) && t.safe_digest == digest(t))
    end

    def self.audit!(t, actor_id, operation, reason = nil, details = {})
      SafeAudit.create!(tournament_id: t&.id, pond_id: t&.pond_id, actor_id: actor_id, operation: operation, reason: reason, details: details, created_at: Time.current)
    end

    def self.text!(raw, label, max, required: true)
      value = raw.to_s.strip
      check!(raw.is_a?(String) && value.length <= max && (!required || value.present?), "Vui lòng nhập #{label} (tối đa #{max} ký tự).")
      value
    end

    def self.invalidate!(t, actor_id, before)
      after = snapshot(t)
      return if before == after
      if %w[pending approved].include?(t.safe_state)
        t.update!(safe_state: "changes", safe_digest: nil, safe_reason: "Thông tin, thể lệ, phí hoặc phần thưởng đã thay đổi. Cần gửi duyệt lại.", safe_revision: t.safe_revision + 1)
        audit!(t, actor_id, "material_change", t.safe_reason, { before: before, after: after, revision: t.safe_revision })
      end
    end

    def self.submit!(t, user, params)
      check!(t.owner_id == user.id || user.admin?, "Chỉ chủ hồ hoặc quản trị viên được gửi duyệt.")
      check!(!revoked?(t.owner_id) && !revoked?(user.id), "Tài khoản tổ chức đã bị khóa.")
      check!(%w[draft changes rejected].include?(t.safe_state), "Hồ sơ đang chờ duyệt, đã duyệt hoặc bị đình chỉ.")
      check!(params[:terms_version] == VERSION && params[:consent].to_s == "true", "Cần đọc và đồng ý cam kết hiện hành.")
      source = params[:source].to_s
      reward = params[:reward_type].to_s
      check!(%w[owner sponsor mixed none].include?(source) && %w[cash goods mixed none].include?(reward), "Chọn nguồn và loại giải thưởng.")
      check!(source == "none" ? reward == "none" : reward != "none", "Nguồn và loại phần thưởng không khớp.")
      check!(reward != "none" || (!t.competition? && !t.gift_programs.exists? && Array(t.spontaneous_gifts).empty?), "Chương trình có giải/quà cần khai báo nguồn thưởng.")
      declaration = {
        "version" => VERSION, "source" => source, "reward_type" => reward,
        "sponsor" => text!(params[:sponsor].to_s, "đơn vị tài trợ", 500, required: %w[sponsor mixed].include?(source)),
        "fees" => text!(params[:fees], "các khoản phí (ghi Không nếu miễn phí)", 1000),
        "explanation" => text!(params[:explanation], "giải thích nguồn tiền, thể lệ và phần thưởng", 2000),
        "spontaneous" => text!(params[:spontaneous].to_s, "phạm vi Rung/quà đột xuất", 1000, required: false),
        "consented_by" => user.id, "consented_at" => Time.current.iso8601
      }
      t.update!(safe_state: "pending", safe_declaration: declaration, safe_revision: t.safe_revision + 1, safe_digest: digest(t), safe_reason: nil)
      audit!(t, user.id, "submit", nil, { revision: t.safe_revision, declaration: declaration, snapshot: snapshot(t) })
    end

    def self.review!(t, user, params)
      check!(user.admin?, "Chỉ quản trị viên được kiểm duyệt.")
      choice = params[:decision].to_s
      reason = text!(params[:reason], "lý do", 1500)
      check!(params[:revision].to_s == t.safe_revision.to_s, "Hồ sơ đã thay đổi. Tải lại trước khi kiểm duyệt.")
      # Prevent self-approval even when an administrator submitted on behalf of the pond.
      independent = t.owner_id != user.id && t.safe_declaration["consented_by"] != user.id && !t.operators.exists?(user_id: user.id)
      case choice
      when "approved"
        check!(independent, "Không được tự duyệt giải của mình hoặc giải mình đồng điều hành.")
        check!(t.safe_state == "pending" && t.deleted_at.nil? && !revoked?(t.owner_id), "Hồ sơ không đủ điều kiện duyệt.")
        check!(params[:verified].to_s == "true", "Xác nhận đã kiểm tra chủ hồ, nguồn thưởng và thể lệ.")
        check!(t.safe_declaration["version"] == VERSION && t.safe_digest == digest(t), "Hồ sơ đã thay đổi. Yêu cầu gửi duyệt lại.")
      when "changes", "rejected"
        check!(%w[pending approved suspended].include?(t.safe_state), "Không có hồ sơ phù hợp.")
      when "suspended"
        check!(t.safe_state != "suspended", "Chương trình đã đình chỉ.")
      when "reinstate"
        check!(t.safe_state == "suspended", "Chỉ mở lại hồ sơ đình chỉ.")
        choice = "changes" # Requires independent new review, never directly approves.
      else
        raise Error, "Thao tác không hợp lệ."
      end
      old = t.safe_state
      attrs = { safe_state: choice, safe_reason: reason, safe_revision: t.safe_revision + 1 }
      attrs[:safe_digest] = nil unless choice == "approved"
      attrs[:safe_hold] = true if choice == "suspended"
      t.update!(attrs)
      GiftAllocation.refresh!(t) if choice == "approved" && t.live?
      audit!(t, user.id, "review", reason, { from: old, to: choice, revision: t.safe_revision, organizer_verified: choice == "approved", snapshot: snapshot(t) })
    end

    def self.status(t, manage: false)
      data = { state: t.safe_state, allowed: allowed?(t) && t.safe_digest == digest(t), version: VERSION }
      data.merge!(revision: t.safe_revision, reason: t.safe_reason, hold: t.safe_hold, declaration: t.safe_declaration) if manage
      data
    end

    def self.hold!(t, user, hold, reason)
      check!(user.admin?, "Chỉ quản trị viên được thay đổi lưu giữ.")
      check!(hold || t.safe_state != "suspended", "Xử lý đình chỉ trước khi gỡ giữ dữ liệu.")
      unless hold
        reports = SafeAudit.where(tournament_id: t.id, operation: "report").pluck(:id).map(&:to_s)
        resolved = SafeAudit.where(tournament_id: t.id, operation: "resolve_report").pluck(:details).map { |r| r["report_id"].to_s }
        check!((reports - resolved).empty?, "Cần xử lý tất cả phản ánh trước khi gỡ giữ dữ liệu.")
      end
      t.update!(safe_hold: hold, safe_revision: t.safe_revision + 1)
      audit!(t, user.id, hold ? "hold" : "release_hold", reason, { revision: t.safe_revision })
    end
  end
end
