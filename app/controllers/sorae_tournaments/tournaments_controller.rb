# frozen_string_literal: true

require "base64"
require "tempfile"
require "bigdecimal"
require "json"
require "csv"
require "securerandom"
require "digest"

module ::SoraeTournaments
  class TournamentsController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    requires_login except: [:index, :show, :slug_show, :pond_tournament]
    before_action :privacy_headers
    before_action :load_tournament, except: [:index, :create, :slug_show, :restore, :editor_image, :safe_admin, :safe_review, :safe_hold, :safe_global, :safe_restrict, :safe_resolve_report]
    before_action :require_manager, only: [:destroy, :update, :update_info, :add_media, :remove_media, :manual_registration, :manual_withdraw, :decision, :result, :transition, :draw, :live_count, :weigh, :void_weighing, :correct_weighing, :requalify, :bulk_weight_candidates, :bulk_weight, :void_bulk_weight, :most_criteria, :seat_status, :manual_award, :copy, :gift_program, :gift_deliver, :report, :recurrence, :privacy, :spontaneous_gift]
    before_action :require_owner, only: [:destroy, :privacy, :copy, :recurrence, :operators, :operator_search, :grant_operator, :revoke_operator]
    before_action :require_registered_mode, only: [:register, :withdraw, :manual_registration, :manual_withdraw, :decision, :result, :draw]
    before_action :require_live_mode, only: [:live_count, :weigh, :void_weighing, :correct_weighing, :requalify, :bulk_weight_candidates, :bulk_weight, :void_bulk_weight, :most_criteria, :seat_status, :manual_award, :gift_program, :gift_deliver, :report, :recurrence, :spontaneous_gift]
    before_action :require_active_user, except: [:index, :show, :slug_show, :pond_tournament]
    rescue_from ActiveRecord::RecordInvalid, with: :validation_error
    rescue_from ArgumentError, with: :invalid_value

    STATUS_TEXT = {
      "open" => "Mở đăng ký",
      "closed" => "Đã chốt danh sách",
      "running" => "Đang thi đấu",
      "settling" => "Đã hết giờ – Chờ trao giải",
      "finished" => "Đã có kết quả",
      "cancelled" => "Đã hủy",
    }.freeze
    REG_TEXT = {
      "pending" => "Chờ duyệt",
      "approved" => "Đã xác nhận",
      "rejected" => "Không được duyệt",
      "withdrawn" => "Đã hủy đăng ký",
    }.freeze

    class RuleViolation < StandardError; end
    rescue_from RuleViolation, Safe::Error do |e|
      render json: { errors: [e.message] }, status: :unprocessable_entity
    end

    def index
      return render("default/empty") unless request.format.json? || request.xhr?

      # ApplicationController renders the normal Discourse Ember shell for HTML.
      page = [params[:page].to_i, 1].max.clamp(1, 10_000)
      manager_pond = requested_manager_pond
      trash = params[:trash] == "true"
      raise Discourse::InvalidAccess if manager_only? && !manager_pond && trash
      require_active_user if trash
      raise Discourse::InvalidAccess if trash && !can_create?
      scope = (trash ? Tournament.trashed.order(deleted_at: :desc, id: :desc) :
        Tournament.visible.order(created_at: :desc, id: :desc)).includes(:owner, :pond)
      scope = scope.where(owner_id: current_user.id) if trash && !site_admin?
      scope = scope.where(pond_id: manager_pond.id, owner_id: manager_pond.owner_id) if manager_pond
      unless trash
        public_scope = Safe.public_scope(scope.where(visibility_mode: "public"))
        scope = if manager_pond
          scope
        elsif manager_only?
          public_scope
        elsif site_admin?
          scope
        elsif active_member?
          public_scope.or(managed_scope(scope))
        else
          public_scope
        end
      end
      # Every filter and aggregate operates on the same authorized relation.
      # Hidden identity/location/schedule must not be discoverable via search,
      # author filters, counts, or page totals.
      identity = list_field_sql("identity")
      location = list_field_sql("location")
      schedule = list_field_sql("schedule")
      pond = nil
      if params[:pond].present?
        scope = scope.where(identity)
        pond = Pond.find_by!(slug: params[:pond])
        scope = scope.where(pond_id: pond.id).or(scope.where(pond_id: nil, owner_id: pond.owner_id, pond_name: pond.name))
      end
      if params[:day].present?
        scope = scope.where(schedule)
        check!(/\A\d{4}-\d{2}-\d{2}\z/.match?(params[:day].to_s), "Ngày không hợp lệ.")
        begin
          day = Date.iso8601(params[:day])
          from = Time.iso8601("#{day}T00:00:00+07:00")
        rescue ArgumentError
          raise RuleViolation, "Ngày không hợp lệ."
        end
        scope = scope.where("starts_at < ? AND ends_at >= ?", from + 1.day, from)
      end
      owner_filter = params[:owner].to_s.strip[0, 100]
      if owner_filter.present?
        owner_user = User.find_by(username_lower: owner_filter.delete_prefix("@").downcase)
        scope = owner_user ? scope.where(identity).where(owner_id: owner_user.id) : scope.none
      end
      mine = params[:mine] == "true"
      if mine
        require_active_user
        scope = managed_scope(scope)
      end
      query = params[:q].to_s.strip[0, 120]
      if query.present?
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query.downcase)}%"
        matching_users = User.where("username_lower LIKE ?", pattern).select(:id)
        title_matches = scope.where("LOWER(title) LIKE ?", pattern)
        pond_matches = scope.where(identity).where("LOWER(pond_name) LIKE ?", pattern)
        author_matches = scope.where(identity).where(owner_id: matching_users)
        address_matches = scope.where(location).where("LOWER(address) LIKE ?", pattern)
        scope = title_matches.or(pond_matches).or(author_matches).or(address_matches)
      end
      scope = scope.where(program_kind: params[:kind]) if %w[tournament event daily].include?(params[:kind])
      # A hidden schedule must not be inferred from a time-dependent bucket.
      list_now = Time.current
      now_sql = Tournament.connection.quote(list_now)
      bucket = "CASE WHEN status = 'running' AND (#{schedule}) AND ends_at <= #{now_sql} THEN 'settling' WHEN status = 'running' AND (#{schedule}) AND starts_at > #{now_sql} THEN 'upcoming' WHEN status = 'running' THEN 'running' WHEN status = 'settling' THEN 'settling' WHEN status IN ('open','closed') THEN 'upcoming' WHEN status = 'finished' THEN 'finished' ELSE 'cancelled' END"
      totals = scope.except(:order, :includes).group(Arel.sql(bucket)).count
      status_filter = params[:status].to_s
      scope = scope.where("#{bucket} = ?", status_filter) if %w[running settling upcoming finished cancelled].include?(status_filter)
      unless trash
        order = "CASE (#{bucket}) WHEN 'running' THEN 0 WHEN 'settling' THEN 1 WHEN 'upcoming' THEN 2 WHEN 'finished' THEN 3 ELSE 4 END"
        scope = scope.reorder(Arel.sql(order), created_at: :desc, id: :desc)
      end
      items = scope.offset((page - 1) * 20).limit(21).to_a
      counts = Registration.where(tournament_id: items.map(&:id), status: "approved").group(:tournament_id).count
      rows = items.first(20).map do |t|
        manage = management_view?(t)
        row = summary(t, counts.fetch(t.id, 0))
        row[:safe] = Safe.status(t, manage: manage)
        unless trash
          row.merge!(list_preview(t, manage))
          row[:list_bucket] = case t.status
          when "running"
            if (manage || Visibility.flags(t)["schedule"]) && t.ends_at <= list_now
              "settling"
            elsif (manage || Visibility.flags(t)["schedule"]) && t.starts_at > list_now
              "upcoming"
            else
              "running"
            end
          when "settling", "finished", "cancelled"
            t.status
          else
            "upcoming"
          end
        end
        row = manage ? row.merge(display: Visibility::FIELDS.index_with { true }, visibility_mode: t.visibility_mode, share_path: Visibility.share_path(t)) : Visibility.filter(row, t)
        if trash
          row.merge(deleted_label: datetime_display(t.deleted_at))
        else
          row
        end
      end
      # Only expose author metadata if an authorized result with visible identity exists.
      author = rows.find { |r| r[:owner_info].present? }&.dig(:owner_info) if owner_filter.present?
      render json: {
        items: rows, totals: totals, server_now: list_now.iso8601, author: author, owner: (owner_filter if owner_filter.present?), mine: mine, q: query, status: status_filter,
        pond: params[:pond], pond_name: (pond.name if pond && items.any? { |t| management_view?(t) || Visibility.flags(t)["identity"] }), pond_address: (pond.address if pond && items.any? { |t| management_view?(t) || Visibility.flags(t)["location"] }), day: params[:day], kind: params[:kind],
        manager_pond: manager_pond && { id: manager_pond.id, name: manager_pond.name, address: manager_pond.address, capacity: ::SoraeManager::Profile.find_by(pond_id: manager_pond.id)&.seat_count },
        manager_context: manager_pond.present?, manager_entry: manager_only? && manager_access?,
        can_create: !trash && can_create? && (!manager_only? || manager_pond.present?),
        can_manage_trash: can_create? && (!manager_only? || manager_pond.present?),
        trash: trash,
        logged_in: current_user.present?, safe_admin: site_admin?,
        page: page,
        has_more: items.length > 20,
      }
    end

    def show
      render json: detail(@tournament)
    end

    def create
      raise Discourse::InvalidAccess unless can_create?
      Safe.check!(!Safe.revoked?(current_user.id), "Tài khoản đã bị khóa tạo giải.")
      t = nil
      Tournament.transaction do
        attrs = tournament_params
        pond = requested_manager_pond
        raise Discourse::InvalidAccess if manager_only? && !pond
        owner_id = pond&.owner_id || current_user.id
        Safe.check!(!Safe.revoked?(owner_id), "Chủ hồ đã bị khóa tạo giải.")
        if pond
          profile = ::SoraeManager::Profile.lock.find_by(pond_id: pond.id)
          check!(profile.present?, "Kích hoạt quản lý hồ trước khi tạo chương trình.")
          check!(!profile.archived_at, "Hồ đã lưu trữ. Khôi phục trước khi tạo giải.")
          pond.lock!
          attrs.merge!(pond_id: pond.id, pond_name: pond.name, address: pond.address, capacity: profile.seat_count)
          attrs[:manager_managed] = attrs[:mode] == "live"
        end
        previous = Tournament.visible.where(owner_id: owner_id, program_kind: attrs[:program_kind] || "tournament").where.not(visibility_fields: nil).order(updated_at: :desc).first
        mode = previous&.visibility_mode || "public"
        t = Tournament.create!(attrs.merge(owner_id: owner_id, status: "open",
          visibility_mode: mode, visibility_fields: previous&.visibility_fields || Visibility.defaults(attrs[:program_kind]),
          share_token: (SecureRandom.hex(24) if mode == "link")))
        associate_pond!(t)
        apply_rules_editor!(t)
      end
      render json: { id: t.id, public_path: tournament_path(t) }, status: :created
    rescue ActiveRecord::RecordNotUnique
      raise RuleViolation, "Đường dẫn giải vừa được sử dụng. Vui lòng thử lại."
    end

    # Native editor image upload, including before a program has been created.
    # Uses the same validated Discourse storage pipeline as catch photos.
    def editor_image
      upload = nil
      if params[:event_id].present?
        t = Tournament.visible.find_by(id: params[:event_id])
        raise Discourse::InvalidAccess unless t && manager?(t)
        t.with_lock do
          raise Discourse::InvalidAccess unless t.deleted_at.nil? && manager?(t)
          upload = receive_photo(params[:photo_data])
          check!(upload.present?, "Chọn ảnh để tải lên.")
        end
      else
        raise Discourse::InvalidAccess unless can_create?
        upload = receive_photo(params[:photo_data])
      end
      check!(upload.present?, "Chọn ảnh để tải lên.")
      render json: { success: true, url: Discourse.store.cdn_url(upload.url) }
    end

    # Clone reusable settings and public graphics, never people, money, or results.
    def copy
      source = @tournament
      Safe.check!(!Safe.revoked?(source.owner_id) && !Safe.revoked?(current_user.id), "Tài khoản đã bị khóa tạo giải.")
      created = nil
      with_visible_tournament_lock do
        attrs = source.attributes.slice("title", "pond_name", "address", "fishing_type", "fee_vnd",
          "fee_text", "capacity", "rules", "rules_blocks", "rules_markdown", "prizes", "prizes_markdown", "mode", "program_kind", "recording_mode", "award_mode", "award_biggest",
          "award_smallest", "award_categories", "qualifying_species", "min_weight_grams", "one_award_per_seat",
          "photo_required", "seat_warning_minutes", "suppress_legacy_pond_logo", "visibility_mode", "visibility_fields")
        if params[:next_occurrence] == "true"
          check!(source.live? && source.recurrence_days.present?, "Hãy lưu lịch lặp trước.")
          zone = "Asia/Ho_Chi_Minh"
          root = source.source_template_id || source.id
          base = [Time.current.in_time_zone(zone).to_date, source.starts_at.in_time_zone(zone).to_date].max
          latest = Tournament.where(source_template_id: root).maximum(:occurrence_date)
          base = [base, latest].compact.max
          date = (1..7).map { |n| base + n }.find { |d| source.recurrence_days.include?(d.wday) }
          check!(date.present?, "Không tìm thấy ngày lặp.")
          offset = (date - source.starts_at.in_time_zone(zone).to_date).to_i.days
          attrs.merge!("starts_at" => source.starts_at + offset, "ends_at" => source.ends_at + offset,
            "source_template_id" => root, "occurrence_date" => date, "recurrence_days" => source.recurrence_days)
        else
          attrs["title"] = params[:title].to_s.strip
          attrs["starts_at"] = parse_datetime(params[:starts_at])
          attrs["ends_at"] = parse_datetime(params[:ends_at])
        end
        if attrs["award_categories"].present?
          attrs["award_categories"] = attrs["award_categories"].map do |row|
            AwardConfiguration::MANUAL_CONFIRM.include?(row["kind"]) ? row.merge("decision_mode" => "manual") : row
          end
        end
        # Preserve exact pond ownership for Manager copies, including admin copies.
        pond = requested_manager_pond
        raise Discourse::InvalidAccess if pond && source.pond_id != pond.id
        if pond
          profile = ::SoraeManager::Profile.find_by(pond_id: pond.id)
          check!(profile.present?, "Kích hoạt hồ trước khi sao chép.")
          pond.lock!
          check!(!pond.manager_archived?, "Hồ đã lưu trữ.")
          attrs.merge!("pond_id" => pond.id, "pond_name" => pond.name, "address" => pond.address,
            "capacity" => profile.seat_count, "manager_managed" => source.live?)
        end
        source.pond&.lock!
        check!(!source.pond&.manager_archived?, "Hồ đã lưu trữ.")
        created = Tournament.create!(attrs.merge("owner_id" => (pond&.owner_id || current_user.id), "status" => "open",
          "manual_count" => 0, "manual_award_results" => {}, "share_token" => (SecureRandom.hex(24) if source.visibility_mode == "link")))
        ids = {}
        source.media_items.where(kind: %w[event_logo pond_logo prize_photo rule_photo]).includes(:upload).each do |media|
          next unless media.upload && !media.upload.secure?
          item = created.media_items.create!(kind: media.kind, award_key: media.award_key, upload: media.upload,
            caption: media.caption, created_by_id: current_user.id)
          ids[media.id] = item.id
        end
        if source.pond&.logo_upload && !source.suppress_legacy_pond_logo && !created.media_items.exists?(kind: "pond_logo")
          upload = source.pond.logo_upload
          created.media_items.create!(kind: "pond_logo", upload: upload, created_by_id: current_user.id) unless upload.secure?
        end
        if source.rules_blocks.present?
          blocks = source.rules_blocks.filter_map do |block|
            next block if block["type"] == "text"
            block.merge("media_id" => ids[block["media_id"]]) if ids[block["media_id"]]
          end
          created.update!(rules_blocks: blocks)
        end
        associate_pond!(created)
        source.gift_programs.each do |gift|
          shift = created.starts_at - source.starts_at
          created.gift_programs.create!(gift.attributes.except("id","tournament_id","created_at","updated_at","stopped_at","pause_windows","permanently_stopped").merge(
            "starts_at" => gift.starts_at + shift, "ends_at" => gift.ends_at + shift))
        end
      end
      render json: { id: created.id, public_path: tournament_path(created) }, status: :created
    rescue ActiveRecord::RecordNotUnique
      raise RuleViolation, "Đường dẫn vừa được dùng. Vui lòng thử lại."
    end

    # Public, stable slug; legacy pond profile URLs lead back to the flat list.
    def slug_show
      t = Tournament.find_by(public_slug: params[:tournament_slug])
      if t
        raise Discourse::NotFound if t.deleted_at.present?
        authorize_view!(t) if request.format.json? || request.xhr?
        return render("default/empty") unless request.format.json? || request.xhr?
        return render json: detail(t)
      end
      if Pond.exists?(slug: params[:tournament_slug])
        params[:pond] = params[:tournament_slug]
        return index if request.format.json? || request.xhr?
        return redirect_to("/giai-dau?pond=#{params[:pond]}")
      end
      raise Discourse::NotFound
    end

    def pond_tournament
      raise Discourse::NotFound unless @tournament.pond&.slug == params[:pond_slug]
      return render("default/empty") unless request.format.json? || request.xhr?
      render json: detail(@tournament)
    end

    # Owner or admin reversible deletion: preserve results, media references, and the
    # reserved public slug. All public routes and manager mutations exclude trash.
    def destroy
      with_visible_tournament_lock do
        Safe.check!(!@tournament.safe_hold, "Dữ liệu đang được lưu giữ. Liên hệ quản trị viên.")
        check!(!manager_links(@tournament)&.where(released_at: nil)&.exists?, "Trả các ô liên kết Manager trước khi xóa giải.")
        if defined?(::SoraeManager::Booking) && ::SoraeManager::Booking.column_names.include?("tournament_id")
          check!(!::SoraeManager::Booking.exists?(tournament_id: @tournament.id,status: "reserved"),"Hủy đặt ô trong Manager trước khi xóa giải.")
        end
        check!(params[:confirm] == "true", "Hãy xác nhận xóa giải đấu.")
        @tournament.update!(deleted_at: Time.current, deleted_by_id: current_user.id)
        log_change!(@tournament, "Xóa giải vào thùng rác", {}, { deleted_at: @tournament.deleted_at.iso8601 })
      end
      success
    end

    def restore
      t = Tournament.trashed.find_by(id: params[:id])
      raise Discourse::NotFound unless t
      raise Discourse::InvalidAccess unless owner_manager?(t)
      t.with_lock do
        raise Discourse::InvalidAccess unless owner_manager?(t)
        raise Discourse::NotFound if t.deleted_at.nil?
        check!(!t.pond&.manager_archived?, "Hồ đã lưu trữ. Khôi phục hồ trước.")
        deleted = t.deleted_at.iso8601
        t.update!(deleted_at: nil, deleted_by_id: nil)
        log_change!(t, "Khôi phục giải", { deleted_at: deleted }, { deleted_at: nil })
      end
      success
    end

    def update
      with_visible_tournament_lock do
        check!(@tournament.status == "open", "Thể thức đã khóa. Hãy mở lại mục Chỉnh sửa thông tin giải.")
        # Registered events keep their previous immutability rules.
        check!(!@tournament.registrations.exists?, "Đã có người đăng ký. Không được thay đổi điều lệ hoặc thông tin giải.")
        check!(!@tournament.weighings.exists?, "Giải đã có kết quả cân.")
        attrs = tournament_params
        fixed_manager_fields!(@tournament, attrs)
        if @tournament.mode != attrs[:mode] || @tournament.program_kind != attrs[:program_kind]
          check!(!@tournament.gift_programs.exists?, "Chương trình đã có cấu hình quà. Không đổi loại.")
          check!(@tournament.manual_count.zero? && !@tournament.seat_events.exists?, "Giải đã có suất đặt hoặc lịch sử nhận ô. Không thể đổi chế độ.")
        end
        validate_schedule_changes!(attrs)
        previous = snapshot_event(@tournament)
        @tournament.update!(attrs)
        associate_pond!(@tournament)
        apply_rules_editor!(@tournament)
        cleanup_prize_photos!(@tournament)
        log_event_edit!(@tournament, previous)
      end
      success
    end

    # Display information remains editable in every status. Active events can
    # also adjust schedule/capacity; existing weigh-ins retain their weight and
    # are requalified if their timestamps fall outside the revised interval.
    def update_info
      with_visible_tournament_lock do
        attrs = params.require(:tournament).permit(:title, :pond_name, :address, :fishing_type, :fee_text,
          :rules, :rules_markdown, :prizes, :prizes_markdown, :award_biggest, :award_smallest, :seat_warning_minutes, :award_categories_json,
          :starts_at, :ends_at, :capacity, :rules_editor_json, :recording_mode, :qualifying_species, :min_weight_kg,
          :one_award_per_seat, :photo_required).to_h.symbolize_keys
        attrs.delete(:rules_editor_json)
        award_change_reason = nil
        attrs[:starts_at] = parse_datetime(attrs[:starts_at]) if attrs.key?(:starts_at)
        attrs[:ends_at] = parse_datetime(attrs[:ends_at]) if attrs.key?(:ends_at)
        attrs[:capacity] = parse_number(attrs[:capacity]) if attrs.key?(:capacity)
        validate_schedule_changes!(attrs)
        attrs[:fee_text] = attrs[:fee_text].to_s.strip.presence if attrs.key?(:fee_text)
        attrs[:fee_vnd] = 0 if attrs.key?(:fee_text)
        attrs[:seat_warning_minutes] = parse_number(attrs[:seat_warning_minutes]) if attrs.key?(:seat_warning_minutes)
        scoring_fields = %i[recording_mode qualifying_species min_weight_kg one_award_per_seat photo_required]
        if scoring_fields.any? { |key| attrs.key?(key) }
          check!(@tournament.live? && %w[open running settling].include?(@tournament.status), "Chỉ sửa thể thức trước khi công bố kết quả.")
          attrs[:min_weight_grams] = parse_kg(attrs.delete(:min_weight_kg).presence || "0") if attrs.key?(:min_weight_kg)
          %i[one_award_per_seat photo_required].each { |key| attrs[key] = attrs[key].to_s == "true" if attrs.key?(key) }
          if attrs.fetch(:recording_mode, @tournament.recording_mode) == "count"
            attrs[:min_weight_grams] = 0
          end
        end
        if attrs.key?(:award_categories_json)
          check!(@tournament.live?, "Hạng mục này chỉ dành cho giải trực tiếp.")
          proposed = parse_award_config(attrs.delete(:award_categories_json))
          current = AwardConfiguration.effective(@tournament)
          if current.map { |c| c.except("prize") } != proposed.map { |c| c.except("prize") }
            check!(%w[open running settling].include?(@tournament.status), "Giải đã công bố; chỉ sửa phần thưởng.")
            check!(params[:award_change_confirm] == "true", "Xác nhận thay đổi hạng mục.")
            award_change_reason = params[:award_change_reason].to_s.strip
            check!(award_change_reason.length <= 200, "Lý do chỉnh sửa tối đa 200 ký tự.")
            check!(award_change_reason.length >= 3, "Nhập lý do chỉnh sửa hạng mục.")
            proposed.each { |row| row["decision_mode"] = "manual" if AwardConfiguration::MANUAL_CONFIRM.include?(row["kind"]) }
          end
          if attrs.fetch(:recording_mode, @tournament.recording_mode) == "count"
            check!(proposed.none? { |row| !AwardConfiguration.manual?(row) && (%w[biggest smallest nearest].include?(row["kind"]) || (row["min_weight_grams"] || 0).positive?) }, "Chế độ số lượng không hỗ trợ hạng mục tự động yêu cầu cân.")
          end
          attrs.merge!(award_config_attrs(proposed))
        end
        if @tournament.live? && @tournament.competition? && attrs.fetch(:recording_mode, @tournament.recording_mode) == "count"
          config = attrs[:award_categories] || AwardConfiguration.effective(@tournament)
          check!(config.none? { |row| !AwardConfiguration.manual?(row) && (%w[biggest smallest total nearest].include?(row["kind"]) || (row["min_weight_grams"] || 0).positive?) }, "Chọn chế độ kết hợp nếu có giải yêu cầu cân.")
        end
        previous = snapshot_event(@tournament)
        @tournament.update!(attrs)
        associate_pond!(@tournament)
        apply_rules_editor!(@tournament)
        if award_change_reason
          old_results = @tournament.manual_award_results.deep_dup
          old_auto = @tournament.confirmed_auto_awards.deep_dup
          valid_keys = proposed.select { |row| AwardConfiguration.manual?(row) && current.any? { |old| old["key"] == row["key"] && old["kind"] == row["kind"] } }.map { |row| row["key"] }
          retained_auto = proposed.reject { |row| AwardConfiguration.manual?(row) }.map { |row| row["key"] }
          @tournament.update!(manual_award_results: old_results.slice(*valid_keys),
            confirmed_auto_awards: @tournament.confirmed_auto_awards.slice(*retained_auto))
          cleanup_prize_photos!(@tournament)
          log_change!(@tournament, "Điều chỉnh hạng mục trao giải", { award_categories: current, manual_award_results: old_results, confirmed_auto_awards: old_auto }, { award_categories: proposed, manual_award_results: @tournament.manual_award_results, confirmed_auto_awards: @tournament.confirmed_auto_awards }, award_change_reason)
          reconcile_manual_awards!(@tournament)
        end
        log_event_edit!(@tournament, previous)
      end
      success
    end

    def add_media
      with_visible_tournament_lock do
        kind = params[:kind]
        check!(%w[event_logo pond_logo award_photo prize_photo].include?(kind), "Loại hình ảnh không hợp lệ.")
        caption = params[:caption].to_s.strip.presence
        check!(caption.nil? || caption.length <= 200, "Chú thích tối đa 200 ký tự.")
        if kind == "award_photo"
          check!(@tournament.media_items.where(kind: kind).count < 12, "Mỗi giải tối đa 12 ảnh trao giải.")
        end
        award_key = nil
        if kind == "prize_photo"
          award_key = params[:award_key]
          check!(@tournament.live? && AwardConfiguration.effective(@tournament).any? { |c| c["key"] == award_key }, "Không tìm thấy hạng mục trao giải.")
        end
        upload = receive_photo(params[:photo_data])
        check!(upload.present?, "Hãy chọn ảnh.")
        if kind == "prize_photo"
          @tournament.media_items.where(kind: kind, award_key: award_key).destroy_all
        elsif kind != "award_photo"
          @tournament.media_items.where(kind: kind).destroy_all
        end
        @tournament.media_items.create!(kind: kind, award_key: award_key, upload: upload, caption: caption, created_by_id: current_user.id)
        @tournament.update!(suppress_legacy_pond_logo: true) if kind == "pond_logo"
      end
      success
    end

    def remove_media
      with_visible_tournament_lock do
        if params[:media_id] == "legacy-pond-logo"
          raise Discourse::NotFound unless @tournament.pond&.logo_upload && !@tournament.suppress_legacy_pond_logo
          @tournament.update!(suppress_legacy_pond_logo: true)
          @tournament.media_items.where(kind: "pond_logo").destroy_all
        else
          item = @tournament.media_items.find_by(id: params[:media_id])
          raise Discourse::NotFound unless item
          check!(item.kind != "rule_photo", "Hãy gỡ ảnh trong trình soạn điều lệ.")
          @tournament.update!(suppress_legacy_pond_logo: true) if item.kind == "pond_logo"
          item.destroy!
        end
      end
      success
    end

    def manual_registration
      with_visible_tournament_lock do
        check!(@tournament.status == "open", "Chỉ bổ sung cần thủ trước khi chốt danh sách.")
        username = params[:username].to_s.strip.delete_prefix("@")[0,100].downcase
        user = User.find_by(username_lower: username)
        check!(user && user.id.positive? && user.active? && !user.staged? && !user.suspended?, "Không tìm thấy tài khoản hợp lệ.")
        r = @tournament.registrations.find_or_initialize_by(user_id: user.id)
        check!(r.new_record? || %w[withdrawn rejected].include?(r.status), "Cần thủ đã đăng ký.")
        choice = params[:decision] == "approved" ? "approved" : "pending"
        check!(choice != "approved" || @tournament.approved.count < @tournament.capacity, "Giải đã đủ số ô.")
        r.update!(status: choice, seat: nil, weight_grams: nil, fish_count: nil)
        log_change!(@tournament, "Chủ hồ thêm đăng ký", {}, { username: user.username, status: choice })
      end
      success
    end

    def manual_withdraw
      with_visible_tournament_lock do
        check!(@tournament.status == "open", "Chỉ hủy đăng ký khi chưa chốt danh sách.")
        r = registration
        check!(%w[pending approved].include?(r.status), "Đăng ký không còn hiệu lực.")
        r.update!(status: "withdrawn")
        log_change!(@tournament, "Chủ hồ hủy đăng ký", {}, { registration_id: r.id })
      end
      success
    end

    def register
      raise Discourse::InvalidAccess if manager_only?
      with_visible_tournament_lock do
        check!(@tournament.registration_open?, "Giải đã ngừng nhận đăng ký.")
        r = @tournament.registrations.find_or_initialize_by(user_id: current_user.id)
        check!(r.new_record? || r.status == "withdrawn", "Bạn đã đăng ký hoặc đã được xử lý.")
        r.assign_attributes(status: "pending", seat: nil, weight_grams: nil, fish_count: nil)
        r.save!
      end
      success
    end

    def withdraw
      raise Discourse::InvalidAccess if manager_only?
      with_visible_tournament_lock do
        check!(@tournament.status == "open", "Đã chốt danh sách. Vui lòng liên hệ chủ giải.")
        r = @tournament.registrations.find_by(user_id: current_user.id)
        check!(r && %w[pending approved].include?(r.status), "Không có đăng ký để hủy.")
        r.update!(status: "withdrawn")
      end
      success
    end

    def decision
      with_visible_tournament_lock do
        check!(@tournament.status == "open", "Chỉ duyệt khi chưa chốt danh sách.")
        r = registration
        choice = params[:decision]
        check!(r.status == "pending", "Đăng ký đã được xử lý.")
        check!(%w[approved rejected].include?(choice), "Trạng thái không hợp lệ.")
        if choice == "approved"
          check!(@tournament.approved.count < @tournament.capacity, "Giải đã đủ số lượng.")
        end
        r.update!(status: choice)
      end
      success
    end

    def draw
      with_visible_tournament_lock do
        check!(@tournament.status == "closed" && !@tournament.drawn_at, "Chỉ bốc thăm một lần sau khi chốt danh sách.")
        participants = @tournament.approved.to_a.shuffle(random: Random.new(Random.new_seed))
        check!(participants.any?, "Chưa có cần thủ được xác nhận.")
        participants.each_with_index { |r, i| r.update!(seat: i + 1) }
        @tournament.update!(drawn_at: Time.current)
      end
      success
    end

    def result
      with_visible_tournament_lock do
        check!(%w[running finished].include?(@tournament.status), "Chỉ nhập điểm khi đang thi đấu hoặc đã kết thúc.")
        r = registration
        check!(r.status == "approved", "Cần thủ chưa được xác nhận.")
        before = r.attributes.slice("weight_grams", "fish_count")
        reason = r.weight_grams.present? || @tournament.status == "finished" ? correction_reason! : nil
        r.update!(weight_grams: parse_number(params[:weight_grams]), fish_count: parse_number(params[:fish_count]))
        log_change!(@tournament, "Cập nhật kết quả ô #{r.seat}", before, r.attributes.slice("weight_grams", "fish_count"), reason)
      end
      success
    end

    def live_count
      with_visible_tournament_lock do
        check!(%w[open running].include?(@tournament.status), "Giải đã kết thúc hoặc đã hủy.")
        count = parse_number(params[:manual_count])
        check!(count <= @tournament.capacity, "Số ô đã đặt không được vượt quá tổng số ô.")
        check!(count >= @tournament.seat_assignments.booked.count, "Số ô đã đặt không được thấp hơn số ô đã giữ hoặc đang ngồi.")
        before_count = @tournament.manual_count
        @tournament.update!(manual_count: count)
        log_change!(@tournament, "Cập nhật số ô đặt", { manual_count: before_count }, { manual_count: count })
      end
      success
    end

    # Occupancy is independent of catch history and the manually entered booking count.
    # Serialize all state transitions with the same tournament row lock as bookings/weighing.
    def seat_status
      with_visible_tournament_lock do
        check!(%w[open running].include?(@tournament.status) || (@tournament.status == "settling" && %w[check_in supplement].include?(params[:seat_action])), "Giải đã kết thúc hoặc đã hủy.")
        seat = parse_number(params[:seat])
        check!(seat.between?(1, @tournament.capacity), "Ô câu không tồn tại.")
        action = params[:seat_action]
        target_seat = params[:target_seat].to_i
        # Historical participation does not open a physical fishing visit.
        # It remains available at settlement; all active seat commands stay in Manager.
        if action == "supplement"
          check!(!manager_seat_linked?(@tournament, seat) && !manager_booking?(@tournament, seat), "Ô đã có lượt/đặt chỗ Manager. Kiểm tra lịch sử trước khi bổ sung.")
        else
          check!(!@tournament.manager_managed? && !manager_seat_linked?(@tournament, seat) &&
            !manager_booking?(@tournament, seat) &&
            !(target_seat > 0 && (manager_seat_linked?(@tournament, target_seat) || manager_booking?(@tournament,target_seat))),
            "Ô dùng SORAE Manager. Nhận, nối, đổi và trả ô trong mục Điều hành hồ.")
        end
        if action == "supplement"
          supplement_seat!(@tournament, seat, label: params[:angler_label], start_at: params[:session_starts_at],
            confirmed: params[:participation_confirm])
          next
        end
        check!(%w[check_in check_out edit_session extend_session new_session reserve unreserve move move_reservation].include?(action),
          "Không được đổi ô trong ca. Hãy nối ca tại chỗ hoặc nhận ca mới sau khi ca cũ hết giờ.")
        now = Time.current
        actor = current_user.id
        row = @tournament.seat_assignments.find_or_initialize_by(seat: seat)
        target = nil
        label = row.angler_label
        session_start = row.session_starts_at
        session_end = row.session_ends_at

        case action
        when "reserve"
          check!(!row.occupied?, "Ô đang có người ngồi.")
          row.update!(reserved: true, reservation_name: AwardConfiguration.field(params[:reservation_name], 100),
            reservation_at: params[:reservation_at].present? ? parse_datetime(params[:reservation_at]) : nil,
            reservation_note: AwardConfiguration.field(params[:reservation_note], 250), updated_by_id: actor)
          count = @tournament.seat_assignments.booked.count
          @tournament.update!(manual_count: count) if count > @tournament.manual_count
        when "unreserve"
          check!(row.persisted? && row.reserved?, "Ô chưa được đặt trước.")
          row.update!(reserved: false, reservation_name: nil, reservation_at: nil, reservation_note: nil, updated_by_id: actor)
        when "move", "move_reservation"
          check!(action == "move_reservation" ? row.reserved? : (row.occupied? && !@tournament.competition?), "Giải đấu không được đổi ô giữa ca; chỉ đổi khi nhận ca mới.")
          target = parse_number(params[:target_seat])
          check!(target.between?(1, @tournament.capacity) && target != seat, "Ô đích không hợp lệ.")
          check!(!@tournament.seat_assignments.booked.exists?(seat: target), "Ô đích đã có người hoặc được đặt.")
          destination = @tournament.seat_assignments.find_or_initialize_by(seat: target)
          destination.update!(row.attributes.slice("occupied", "reserved", "angler_label", "checked_in_at", "session_starts_at", "session_ends_at", "reservation_name", "reservation_at", "reservation_note").merge("updated_by_id" => actor, "checked_out_at" => nil))
          row.update!(occupied: false, reserved: false, angler_label: nil, reservation_name: nil, reservation_at: nil, reservation_note: nil, session_starts_at: nil, session_ends_at: nil, checked_out_at: now, updated_by_id: actor)
        when "check_in"
          check!(!row.occupied?, "Ô này đang có người ngồi.")
          label = params[:angler_label].to_s.strip.presence
          check!(label.nil? || label.length <= 50, "Tên hiển thị tối đa 50 ký tự.")
          # Keep API compatibility with previous versions; old entries without an end time need manual completion.
          session_start = params[:session_starts_at].present? ? parse_datetime(params[:session_starts_at]) : now
          session_end = params[:session_ends_at].present? ? parse_datetime(params[:session_ends_at]) : nil
          validate_session!(session_start, session_end) if session_end
          validate_check_in_window!(@tournament, session_start)
          row.update!(occupied: true, reserved: false, reservation_name: nil, reservation_at: nil, reservation_note: nil, angler_label: label, checked_in_at: now, checked_out_at: nil, updated_by_id: actor,
            session_starts_at: session_start, session_ends_at: session_end)
          occupied_count = @tournament.seat_assignments.booked.count
          @tournament.update!(manual_count: occupied_count) if occupied_count > @tournament.manual_count
        when "check_out"
          check!(row.persisted? && row.occupied?, "Ô này chưa có người ngồi.")
          row.update!(occupied: false, angler_label: nil, checked_out_at: now, updated_by_id: actor, session_starts_at: nil, session_ends_at: nil)
        when "edit_session"
          check!(row.persisted? && row.occupied?, "Ô chưa có người ngồi.")
          session_start = parse_datetime(params[:session_starts_at])
          session_end = parse_datetime(params[:session_ends_at])
          validate_session!(session_start, session_end)
          label = AwardConfiguration.field(params[:angler_label], 50) if params.key?(:angler_label)
          row.update!(session_starts_at: session_start, session_ends_at: session_end, angler_label: label, updated_by_id: actor)
        when "extend_session"
          check!(row.persisted? && row.occupied? && session_start && session_end, "Hãy bổ sung giờ ca hiện tại trước.")
          extended_end = parse_datetime(params[:session_ends_at])
          check!(extended_end > session_end && extended_end > now, "Giờ kết thúc nối ca phải sau giờ kết thúc hiện tại và thời điểm hiện tại.")
          # Nối ca must be consecutive at this same seat; no target seat accepted.
          check!(params[:target_seat].blank?, "Nối ca không được đổi ô.")
          session_end = extended_end
          validate_session!(session_start, session_end)
          row.update!(session_ends_at: session_end, updated_by_id: actor)
        when "new_session"
          check!(row.persisted? && row.occupied? && session_end && session_end <= now, "Chỉ nhận ca mới hoặc chuyển ô sau khi ca cũ hết giờ.")
          old_end = session_end
          target = params[:target_seat].present? ? parse_number(params[:target_seat]) : seat
          check!(target.between?(1, @tournament.capacity), "Ô đích không hợp lệ.")
          check!(target == seat || !@tournament.seat_assignments.booked.exists?(seat: target), "Ô đích đang có người ngồi.")
          session_start = parse_datetime(params[:session_starts_at])
          session_end = parse_datetime(params[:session_ends_at])
          validate_session!(session_start, session_end)
          check!(session_start >= old_end, "Ca mới không được bắt đầu trước khi ca cũ kết thúc.")
          check!(session_end > now, "Ca mới phải có giờ kết thúc sau hiện tại.")
          if target == seat
            row.update!(checked_in_at: now, checked_out_at: nil, updated_by_id: actor, session_starts_at: session_start, session_ends_at: session_end)
          else
            destination = @tournament.seat_assignments.find_or_initialize_by(seat: target)
            destination.update!(occupied: true, angler_label: label, checked_in_at: now, checked_out_at: nil, updated_by_id: actor,
              session_starts_at: session_start, session_ends_at: session_end)
            row.update!(occupied: false, angler_label: nil, checked_out_at: now, updated_by_id: actor, session_starts_at: nil, session_ends_at: nil)
          end
        end
        @tournament.seat_events.create!(action: action, seat: seat, target_seat: target, angler_label: label, actor_id: actor,
          session_starts_at: session_start, session_ends_at: session_end)
      end
      success
    end

    def weigh
      with_visible_tournament_lock do
        key = params[:request_key].presence
        check!(key.nil? || /\A[a-zA-Z0-9-]{16,64}\z/.match?(key), "Mã yêu cầu không hợp lệ.")
        next if key && @tournament.weighings.exists?(request_key: key, verified_by_id: current_user.id)
        check!(!key || !@tournament.weighings.exists?(request_key: key), "Mã yêu cầu đã được sử dụng.")
        check!(%w[running settling].include?(@tournament.status), "Chỉ cân cá khi đang thi đấu hoặc tổng kết.")
        quantity = params[:fish_quantity].present? ? parse_number(params[:fish_quantity]) : 1
        check!(quantity.between?(1, 50), "Mỗi lần báo từ 1 đến 50 con.")
        check!(quantity == 1 || key.present?, "Báo nhiều cá cần mã yêu cầu để chống gửi trùng.")
        check!(@tournament.weighings.count + quantity <= 3000, "Giải đã đạt giới hạn 3.000 con.")
        seat = parse_number(params[:seat])
        grams = recording_weight!(@tournament, params[:weight_kg])
        check!(grams.nil? || quantity == 1, "Cá có cân phải báo từng con.")
        check!(seat.between?(1, @tournament.capacity), "Ô câu không tồn tại.")
        species = params[:species].to_s.strip.presence || "Chưa ghi loại cá"
        check!(species.length <= 80, "Loại cá tối đa 80 ký tự.")
        weigh_note = params[:weigh_note].to_s.strip.presence
        check!(weigh_note.nil? || weigh_note.length <= 250, "Ghi chú tối đa 250 ký tự.")
        weighed_at = params[:weighed_at].present? ? parse_datetime(params[:weighed_at]) : Time.current
        check!(weighed_at <= Time.current + 60, "Giờ cân không thể ở tương lai.")
        cutoff = catch_cutoff(@tournament)
        confirmed = params[:late_confirm] == "true"
        late_report = params[:late_report] == "true" || params[:quick_supplement] == "true"
        if late_report
          check!(late_supplement_allowed?(@tournament), "Chỉ bổ sung sau khi hết giờ hoặc đang tổng kết.")
          check!(confirmed, "Nhà hồ cần xác nhận cá lên trong thời gian quy định.")
        end
        confirmed_from = confirmed_until = nil
        if params[:caught_at].present?
          caught_at = parse_datetime(params[:caught_at])
        elsif late_report || weighed_at > cutoff || params[:catch_gift_id].present?
          check!(confirmed, "Xác nhận cá lên đúng thời gian quy định hoặc nhập giờ lên cá.")
          confirmed_from, confirmed_until = @tournament.starts_at, [cutoff, weighed_at].min
          if params[:catch_gift_id].present?
            gift = @tournament.gift_programs.find_by(id: params[:catch_gift_id])
            check!(gift.present?, "Chương trình quà không thuộc giải này.")
            confirmed_from = [confirmed_from, gift.starts_at].max
            confirmed_until = [confirmed_until, gift.ends_at, gift.stopped_at].compact.min
            # A late confirmation needs an actual active interval, not a pause.
            # A broad confirmation may still record the fish for the main event,
            # but automatic gifts need an exact time if the interval crosses a pause.
          end
          check!(confirmed_from <= confirmed_until, "Khung giờ xác nhận không hợp lệ.")
          caught_at = nil
        else
          caught_at = weighed_at
        end
        if caught_at
          check!(caught_at <= weighed_at, "Giờ lên cá không được sau giờ cân.")
          check!(caught_at >= @tournament.starts_at && caught_at <= cutoff, "Giờ lên cá phải trong thời gian tính giải.")
        end
        check!(weighed_at <= cutoff || confirmed, "Xác nhận cá đã lên trong thời gian thi đấu trước khi cân muộn.")
        note = qualification_note(@tournament, species, grams, caught_at)
        photo = receive_photo(params[:photo_data])
        check!(!@tournament.photo_required || photo.present?, "Giải này yêu cầu ảnh xác nhận khi cân cá.")
        visit_id = manager_catch_visit(@tournament, seat, caught_at, confirmed_from, confirmed_until)
        if @tournament.manager_managed? || visit_id || manager_booking?(@tournament, seat)
          check!(params[:quick_receive] != "true", "Nhận hoặc liên kết ô trong Manager trước khi báo cá.")
          # A late historical report may exist without a financial visit. Explicitly
          # marked supplementation is permitted, and reported as unlinked for reconciliation.
          historical = late_supplement_allowed?(@tournament) && !manager_seat_linked?(@tournament, seat) &&
            !manager_booking?(@tournament, seat) && (params[:quick_supplement] == "true" ||
              @tournament.seat_events.exists?(seat: seat, action: "supplement"))
          check!(visit_id.present? || historical, "Chưa xác định lượt câu trong Manager. Nhận/ liên kết ô hoặc bổ sung lịch sử khi tổng kết.")
          check!(params[:quick_supplement] != "true" || historical, "Ô đã có lượt Manager. Báo cá theo lượt.")
        end
        if params[:quick_supplement] == "true"
          supplement_seat!(@tournament, seat, label: params[:quick_name], start_at: params[:quick_start],
            confirmed: params[:quick_participation_confirm], expected_reserved: params[:quick_reserved])
        else
          quick_check_in!(@tournament, seat) if params[:quick_receive] == "true"
        end
        quantity.times do |index|
          @tournament.weighings.create!(
            seat: seat, weight_grams: grams, species: species, weighed_at: weighed_at, caught_at: caught_at,
            catch_confirmed_from: confirmed_from, catch_confirmed_until: confirmed_until,
            qualified: note.nil?, qualification_note: note, photo_upload: photo, weigh_note: weigh_note,
            verified_by_id: current_user.id, request_key: index.zero? ? key : nil, manager_visit_id: visit_id,
          )
        end
        reconcile_manual_awards!(@tournament)
        GiftAllocation.refresh!(@tournament)
        log_change!(@tournament, "Báo cá / cân cá", {}, { seat: seat, fish_count: quantity, species: species, weight_grams: grams, caught_at: caught_at&.iso8601, weighed_at: weighed_at.iso8601, photo_upload_id: photo&.id, request_key: key, operation_at: Time.current.iso8601(6) })
      end
      success
    end

    def bulk_weight_candidates
      t = @tournament
      seat = parse_number(params[:seat])
      check!(seat.between?(1, t.capacity), "Ô câu không tồn tại.")
      groups = t.bulk_weights.valid_records.where(seat: seat).to_a
      linked = groups.flat_map(&:fish_ids)
      rows = t.weighings.valid_records.where(seat: seat).includes(:photo_upload).order(:id)
      render json: { fish: rows.map { |r| weighing_row(r).merge(
        in_bulk_weight: linked.include?(r.id),
        bulk_selectable: !linked.include?(r.id) && r.within_catch_window?(t.starts_at, catch_cutoff(t)),
        caught_label: r.confirmed_window? ? "Xác nhận đúng giờ" : datetime_display(r.caught_at || r.weighed_at)) },
        groups: groups.map { |g| bulk_weight_row(g, true) } }
    end

    def bulk_weight
      with_visible_tournament_lock do
        t = @tournament
        check!(%w[running settling].include?(t.status) && t.recording_mode != "count", "Chỉ cân tổng khi đang thi đấu hoặc tổng kết, ở chế độ có cân.")
        key = params[:request_key].to_s
        check!(/\A[a-zA-Z0-9-]{16,64}\z/.match?(key), "Mã yêu cầu không hợp lệ.")
        seat = parse_number(params[:seat])
        check!(seat.between?(1, t.capacity), "Ô câu không tồn tại.")
        raw = params[:fish_ids_json]
        check!(raw.is_a?(String) && raw.bytesize <= 100_000, "Danh sách cá không hợp lệ.")
        begin
          ids = JSON.parse(raw)
        rescue JSON::ParserError
          raise RuleViolation, "Danh sách cá không hợp lệ."
        end
        check!(ids.is_a?(Array) && ids.length.between?(1, 3000) && ids.all? { |id| id.is_a?(Integer) && id.positive? } && ids.uniq == ids, "Danh sách cá không hợp lệ.")
        grams = parse_kg(params[:weight_kg])
        check!(grams.positive?, "Trọng lượng phải lớn hơn 0.")
        previous = t.bulk_weights.find_by(request_key: key)
        if previous
          check!(previous.actor_id == current_user.id && previous.seat == seat && previous.fish_ids.sort == ids.sort && previous.weight_grams == grams && previous.voided_at.nil?, "Mã cân tổng đã được sử dụng.")
          next
        end
        fish = t.weighings.valid_records.where(seat: seat, id: ids).to_a
        check!(fish.length == ids.length && fish.all? { |r| r.within_catch_window?(t.starts_at, catch_cutoff(t)) }, "Chọn đúng cá của ô đã lên trong giờ tính giải.")
        check!((t.bulk_weights.valid_records.pluck(:fish_ids).flatten & ids).empty?, "Có cá đã thuộc lượt cân tổng khác. Tải lại danh sách.")
        check!(fish.any? { |r| r.weight_grams.nil? }, "Chọn ít nhất một con chưa cân riêng.")
        residual = bulk_residual!(grams, fish.map(&:weight_grams))
        g = t.bulk_weights.create!(seat: seat, fish_ids: ids.sort, weight_grams: grams, residual_grams: residual, weighed_at: Time.current, actor_id: current_user.id, request_key: key)
        reconcile_manual_awards!(t)
        log_change!(t, "Cân tổng ##{g.id}", {}, bulk_weight_row(g, true))
      end
      success
    end

    def void_bulk_weight
      with_visible_tournament_lock do
        t = @tournament
        check!(%w[running settling].include?(t.status), "Giải đã công bố cần mở lại trước khi hủy cân tổng.")
        g = t.bulk_weights.valid_records.find_by(id: params[:bulk_id])
        raise Discourse::NotFound unless g
        before = bulk_weight_row(g, true)
        reason = correction_reason!
        g.update!(voided_at: Time.current, voided_by_id: current_user.id, void_reason: reason)
        reconcile_manual_awards!(t)
        log_change!(t, "Hủy cân tổng ##{g.id}", before, bulk_weight_row(g, true), reason)
      end
      success
    end

    def most_criteria
      with_visible_tournament_lock do
        t = @tournament
        check!(t.competition? && %w[open running settling].include?(t.status), "Chỉ sửa tiêu chí trước khi công bố kết quả.")
        check!(params[:confirm] == "true", "Hãy xác nhận thay đổi tiêu chí và xếp hạng.")
        reason = correction_reason!
        categories = AwardConfiguration.effective(t)
        c = categories.find { |item| item["key"] == params[:award_key] && item["kind"] == "most" }
        check!(c.present?, "Không tìm thấy hạng mục nhiều cá nhất.")
        before = c.dup
        c["species_scope"] = params[:species_scope].to_s
        c["species"] = params[:species].to_s
        c["min_weight_grams"] = params[:min_kg].blank? ? nil : parse_kg(params[:min_kg])
        check!(t.recording_mode != "count" || (c["min_weight_grams"] || t.min_weight_grams).zero?, "Chế độ chỉ đếm cá không áp dụng ngưỡng cân.")
        parsed = parse_award_config(categories.to_json)
        t.update!(award_categories: parsed)
        reconcile_manual_awards!(t)
        log_change!(t, "Sửa tiêu chí nhiều cá nhất", before, parsed.find { |item| item["key"] == c["key"] }, reason)
      end
      success
    end

    def void_weighing
      with_visible_tournament_lock do
        check!(%w[running settling finished].include?(@tournament.status), "Chỉ đính chính khi giải đang thi đấu hoặc đã kết thúc.")
        r = @tournament.weighings.find_by(id: params[:weighing_id])
        raise Discourse::NotFound unless r
        check!(r.voided_at.nil?, "Lượt cân đã bị hủy.")
        check_manager_reward_fish!(r)
        check!(!bulk_group_for(@tournament, r.id), "Cá thuộc lượt cân tổng. Hãy hủy cân tổng trước khi hủy cá.")
        reason = params[:reason].to_s.strip
        check!(reason.length.between?(3, 200), "Nhập lý do hủy (3–200 ký tự).")
        before = snapshot_weighing(r)
        r.update!(voided_at: Time.current, voided_by_id: current_user.id, void_reason: reason)
        log_change!(@tournament, "Hủy lượt cân ##{r.id}", before, snapshot_weighing(r), reason)
        reconcile_manual_awards!(@tournament)
        GiftAllocation.refresh!(@tournament)
      end
      success
    end

    def correct_weighing
      with_visible_tournament_lock do
        t = @tournament
        check!(%w[running settling finished].include?(t.status), "Chỉ đính chính trong hoặc sau giải.")
        r = t.weighings.find_by(id: params[:weighing_id])
        raise Discourse::NotFound unless r
        check!(r.voided_at.nil?, "Không sửa lượt cân đã hủy.")
        check_manager_reward_fish!(r)
        reason = correction_reason!
        before = snapshot_weighing(r)
        seat = parse_number(params[:seat])
        grams = recording_weight!(t, params[:weight_kg])
        check!(seat.between?(1, t.capacity), "Ô câu không tồn tại.")
        species = params[:species].to_s.strip.presence || "Chưa ghi loại cá"
        timestamp = params[:weighed_at] == datetime_local(r.weighed_at) ? r.weighed_at : parse_datetime(params[:weighed_at])
        check!(timestamp <= Time.current + 60, "Giờ cân không thể ở tương lai.")
        keep_window = r.confirmed_window? && params[:caught_at].blank?
        caught = if params[:caught_at].present?
          previous = r.caught_at || (r.weighed_at unless r.confirmed_window?)
          previous && params[:caught_at] == datetime_local(previous) ? previous : parse_datetime(params[:caught_at])
        elsif !keep_window
          r.caught_at || timestamp
        end
        check!(!caught || caught <= timestamp, "Giờ lên cá không được sau giờ cân.")
        check!(!keep_window || r.catch_confirmed_until <= timestamp, "Giờ ghi nhận phải sau khoảng thời gian đã xác nhận.")
        qualification = if keep_window && !r.within_catch_window?(t.starts_at, catch_cutoff(t))
          "Ngoài thời gian tính giải"
        else
          qualification_note(t, species, grams, caught)
        end
        group = bulk_group_for(t, r.id)
        if group
          check!(seat == r.seat, "Không đổi ô của cá thuộc cân tổng. Hãy hủy cân tổng trước.")
          check!(keep_window ? r.within_catch_window?(t.starts_at, catch_cutoff(t)) : caught && caught.between?(t.starts_at, catch_cutoff(t)), "Cá thuộc cân tổng phải giữ thời gian trong giờ tính giải.")
          weights = t.weighings.valid_records.where(id: group.fish_ids).map { |fish| fish.id == r.id ? grams : fish.weight_grams }
          check!(weights.length == group.fish_ids.length, "Dữ liệu cân tổng không khớp.")
          prior_group = bulk_weight_row(group, true)
          group.update!(residual_grams: bulk_residual!(group.weight_grams, weights))
          log_change!(t, "Điều chỉnh phần cân tổng ##{group.id}", prior_group, bulk_weight_row(group, true), reason)
        end
        manager_visit_id = r.manager_visit_id
        if t.manager_managed? || manager_visit_id || manager_seat_linked?(t, seat)
          if seat != r.seat || caught != r.caught_at || keep_window != r.confirmed_window?
            prior_visit_id = manager_visit_id
            manager_visit_id = manager_catch_visit(t, seat, caught, (r.catch_confirmed_from if keep_window), (r.catch_confirmed_until if keep_window))
            supplemental = !prior_visit_id && t.seat_events.exists?(seat: seat, action: "supplement") && !manager_seat_linked?(t, seat)
            check!(manager_visit_id.present? || supplemental, "Không xác định được lượt Manager cho thời gian/ô đã sửa.")
          end
        end
        # No new file means preserve the existing evidence. This is the same
        # validated uploader and model upload-reference handling as weigh.
        photo = params[:photo_data].present? ? receive_photo(params[:photo_data]) : r.photo_upload
        r.update!(seat: seat, weight_grams: grams, species: species, weighed_at: timestamp, caught_at: caught, manager_visit_id: manager_visit_id, photo_upload: photo,
          catch_confirmed_from: (r.catch_confirmed_from if keep_window), catch_confirmed_until: (r.catch_confirmed_until if keep_window),
          weigh_note: params[:weigh_note].to_s.strip.presence, qualified: qualification.nil?, qualification_note: qualification)
        log_change!(t, "Đính chính lượt cân ##{r.id}", before, snapshot_weighing(r).merge("corrected_seat" => r.seat), reason)
        reconcile_manual_awards!(t)
        GiftAllocation.refresh!(t)
      end
      success
    end

    # Explicit repair for legacy records; no data mutation on public GET or upgrade.
    def requalify
      with_visible_tournament_lock do
        t = @tournament
        check!(%w[running settling].include?(t.status), "Chỉ xét lại khi đang thi đấu hoặc tổng kết. Giải đã công bố cần mở lại trước.")
        check!(params[:confirm] == "true", "Hãy xác nhận xét lại điều kiện.")
        changed = 0
        t.weighings.valid_records.find_each do |r|
          note = record_qualification_note(t, r)
          next if r.qualified == note.nil? && r.qualification_note == note
          before = snapshot_weighing(r)
          r.update!(qualified: note.nil?, qualification_note: note)
          log_change!(t, "Xét lại điều kiện lượt cá ##{r.id}", before, snapshot_weighing(r), "Chủ hồ xác nhận xét lại theo bộ lọc loại cá.")
          changed += 1
        end
        reconcile_manual_awards!(t)
        GiftAllocation.refresh!(t)
        render json: { success: true, affected: changed }
      end
    end

    def gift_program
      with_visible_tournament_lock do
        t = @tournament
        p = params[:gift_id].present? ? t.gift_programs.find(params[:gift_id]) : t.gift_programs.new
        if params[:operation] == "photo"
          check!(p.persisted?, "Không tìm thấy chương trình.")
          photo = receive_photo(params[:photo_data])
          check!(photo.present?, "Chưa có ảnh.")
          p.update!(photo_upload: photo)
        elsif params[:operation] == "remove_photo"
          check!(p.persisted?, "Không tìm thấy chương trình.")
          p.update!(photo_upload: nil)
        elsif params[:operation] == "stop"
          check!(p.persisted?, "Không tìm thấy chương trình.")
          p.update!(stopped_at: p.stopped_at || Time.current, permanently_stopped: true)
        elsif %w[pause resume].include?(params[:operation])
          check!(p.persisted?, "Không tìm thấy chương trình.")
          now = Time.current
          check!(%w[open running].include?(t.status) && now < [p.ends_at, t.ends_at].min && !p.permanently_stopped, "Chương trình đã kết thúc.")
          windows = p.pause_windows.deep_dup
          before = { pause_windows: windows.deep_dup, stopped_at: p.stopped_at }
          if params[:operation] == "pause"
            check!(now >= p.starts_at && !p.paused? && !p.stopped_at && windows.size < 500, "Không thể tạm dừng chương trình lúc này.")
            windows << { "from" => now.iso8601(6), "until" => nil }
          elsif p.paused?
            windows.last["until"] = now.iso8601(6)
          elsif p.stopped_at
            check!(windows.size < 500, "Đã đạt giới hạn lịch sử tạm dừng.")
            windows << { "from" => p.stopped_at.iso8601(6), "until" => now.iso8601(6) }
          else
            raise RuleViolation, "Chương trình không tạm dừng."
          end
          p.update!(pause_windows: windows, stopped_at: nil)
          log_change!(t, params[:operation] == "pause" ? "Tạm dừng quà ##{p.id}" : "Tiếp tục quà ##{p.id}", before, { pause_windows: windows, stopped_at: nil })
        elsif params[:operation] == "add_stock"
          check!(p.persisted? && !p.stock.nil?, "Chỉ bổ sung số lượng cho chương trình giới hạn quà.")
          delta = parse_number(params[:stock_delta])
          key = params[:request_key].to_s
          check!(/\A[a-zA-Z0-9-]{16,64}\z/.match?(key), "Mã bổ sung quà không hợp lệ.")
          action = "Bổ sung số lượng quà ##{p.id}"
          previous = t.change_logs.where(action: action, actor_id: current_user.id).where("after_data ->> 'request_key' = ?", key).first
          if previous
            check!(previous.after_data["stock_delta"] == delta, "Yêu cầu này đã được xử lý với số lượng khác. Kiểm tra tổng số quà.")
            next
          end
          check!(delta.positive? && p.stock + delta <= 10000, "Số bổ sung phải lớn hơn 0 và tổng không vượt 10.000.")
          old_stock = p.stock
          p.update!(stock: old_stock + delta)
          log_change!(t, action, { stock: old_stock }, { stock: p.stock, stock_delta: delta, request_key: key })
        else
          check!(p.persisted? || t.gift_programs.count < 30, "Tối đa 30 chương trình quà.")
          stock = params[:stock].presence && parse_number(params[:stock])
          operation = params[:operation].presence
          check!([nil, "stock", "edit"].include?(operation), "Thao tác không hợp lệ.")
          check!(p.persisted? || operation.nil?, "Không tìm thấy chương trình.")
          check!(stock.nil? || stock >= p.grants.count, "Số quà không được thấp hơn số đã ghi nhận, kể cả chờ duyệt và chờ trao.")
          if operation == "edit"
            check!(!p.grants.exists?, "Đã ghi nhận quà. Chỉ có thể cập nhật số lượng, ảnh hoặc dừng chương trình.")
          end
          if p.persisted? && (operation == "stock" || (operation.nil? && p.grants.exists?))
            p.update!(stock: stock)
          else
            p.update!(title: params[:title].to_s.strip, reward: params[:reward].to_s.strip,
              starts_at: parse_datetime(params[:starts_at]), ends_at: parse_datetime(params[:ends_at]),
              stock: stock, species: params[:species].to_s.strip.presence,
              min_weight_grams: parse_kg(params[:min_weight_kg].presence || "0"),
              fish_per_gift: parse_number(params[:fish_per_gift].presence || "1"),
              seat_limit: params[:seat_limit].presence && parse_number(params[:seat_limit]),
              manual: params[:manual] == "true", stackable: params[:stackable] != "false")
          end
        end
        GiftAllocation.refresh!(t)
      end
      success
    end

    def gift_deliver
      with_visible_tournament_lock do
        p = @tournament.gift_programs.find(params[:gift_id])
        if params[:operation] == "deliver_all"
          count = p.grants.where(approved: true, delivered_at: nil).update_all(delivered_at: Time.current, delivered_by_id: current_user.id, updated_at: Time.current)
          log_change!(@tournament, "Trao tất cả quà", {}, { gift_id: p.id, affected: count })
        else
          g = p.grants.find(params[:grant_id])
          check!(!g.delivered_at, "Quà này đã trao.")
          case params[:operation]
          when "approve"
            g.update!(approved: true)
            log_change!(@tournament, "Duyệt quà", {}, { gift_id: p.id, seat: g.seat, approved: true })
          when "deliver"
            check!(g.approved, "Hãy xác nhận quà trước.")
            g.update!(delivered_at: Time.current, delivered_by_id: current_user.id)
            log_change!(@tournament, "Trao quà", {}, { gift_id: p.id, seat: g.seat, delivered: true })
          else raise RuleViolation, "Thao tác không hợp lệ."
          end
        end
      end
      success
    end

    def recurrence
      with_visible_tournament_lock do
        days = params[:days].to_s.split(",").reject(&:blank?).map { |d| parse_number(d) }.uniq.sort
        check!(days.all? { |d| d.between?(0,6) }, "Ngày lặp không hợp lệ.")
        before = @tournament.attributes.slice("recurrence_days", "recurrence_auto")
        @tournament.update!(recurrence_days: days, recurrence_auto: params[:auto] == "true" && days.present? && @tournament.source_template_id.nil?)
        log_change!(@tournament, "Cập nhật lịch lặp", before, @tournament.attributes.slice("recurrence_days", "recurrence_auto"))
      end
      success
    end

    def report
      t = @tournament
      safe = ->(v) { s = v.to_s; s.match?(/\A[=+@\-\t\r]/) ? "'" + s : s }
      csv = CSV.generate do |out|
        case params[:kind]
        when "seats"
          out << ["Ô", "Đang câu", "Đặt trước", "Bắt đầu", "Hết ca"]
          t.seat_assignments.order(:seat).each do |r|
            out << [r.seat, r.occupied, r.reserved, (datetime_display(r.session_starts_at) if r.session_starts_at), (datetime_display(r.session_ends_at) if r.session_ends_at)]
          end
        when "bulk_weights"
          out << ["Ô câu", "Mã cân tổng", "Số cá", "Gram cân chung", "Gram chưa phân bổ", "Giờ cân", "Hủy", "ID cá"]
          t.bulk_weights.order(:id).each do |g|
            out << [g.seat, g.id, g.fish_ids.length, g.weight_grams, g.residual_grams, datetime_display(g.weighed_at), g.voided_at.present?, g.fish_ids.join(";")]
          end
        when "gifts"
          out << ["Chương trình", "Quà", "Ô câu", "Số cá", "Đã duyệt", "Đã trao"]
          t.gift_programs.includes(:grants).each do |p|
            p.grants.each { |g| out << [safe.call(p.title), safe.call(p.reward), g.seat, g.fish_ids.length, g.approved, (datetime_display(g.delivered_at) if g.delivered_at)] }
          end
        else
        out << ["Ô câu", "Loại cá", "Gram", "Giờ lên cá", "Giờ ghi nhận/cân", "Hủy", "Số cá", "Đã cân"]
        t.weighings.order(:id).each do |r|
          out << [r.seat, safe.call(r.species), r.weight_grams, (r.confirmed_window? ? "Xác nhận đúng giờ (không rõ giờ chính xác)" : datetime_display(r.caught_at || r.weighed_at)), datetime_display(r.weighed_at), r.voided_at.present?, 1, r.weight_grams.present?]
        end
        end
      end
      send_data "\uFEFF" + csv, filename: "sorae-#{t.id}-can-ca.csv", type: "text/csv; charset=utf-8"
    end

    def transition
      with_visible_tournament_lock do
        if params[:target] == "reopened"
          t = @tournament
          check!(t.status == "finished", "Chỉ mở lại giải đã kết thúc.")
          reason = correction_reason!
          before = { status: t.status, published_at: t.published_at&.iso8601, manual_award_results: t.manual_award_results, confirmed_auto_awards: t.confirmed_auto_awards }
          reopened_categories = t.award_categories&.map { |row| AwardConfiguration::MANUAL_CONFIRM.include?(row["kind"]) ? row.merge("decision_mode" => "manual") : row }
          t.update!(status: t.live? ? "settling" : "running", published_at: nil, manual_award_results: {}, confirmed_auto_awards: {}, award_categories: reopened_categories)
          log_change!(t, "Mở lại giải thi đấu", before, { status: t.status, published_at: nil, manual_award_results: {}, confirmed_auto_awards: {} }, reason)
        elsif @tournament.live?
          transition_live!(params[:target])
        else
        case params[:target]
        when "closed"
          check!(@tournament.status == "open", "Giải không còn mở đăng ký.")
          check!(@tournament.approved.exists?, "Hãy xác nhận ít nhất một cần thủ.")
          @tournament.registrations.where(status: "pending").update_all(status: "rejected", updated_at: Time.current)
          @tournament.update!(status: "closed")
        when "running"
          check!(@tournament.status == "closed" && @tournament.drawn_at, "Cần chốt danh sách và bốc thăm trước.")
          @tournament.update!(status: "running")
        when "finished"
          check!(@tournament.status == "running", "Giải chưa thi đấu.")
          check!(!@tournament.approved.where("weight_grams IS NULL OR fish_count IS NULL").exists?, "Phải nhập kết quả cho tất cả cần thủ.")
          @tournament.update!(status: "finished", published_at: Time.current)
        when "cancelled"
          check!(%w[open closed].include?(@tournament.status), "Không thể hủy giải đã bắt đầu.")
          @tournament.update!(status: "cancelled")
        else
          raise RuleViolation, "Trạng thái không hợp lệ."
        end
        end
      end
      success
    end

    # Manual awards can be confirmed separately after scoring has been finalized.
    # The recipient seat is mandatory so the per-seat award limit can be enforced.
    def manual_award
      with_visible_tournament_lock do
        t = @tournament
        check!(t.competition?, "Chương trình không xếp hạng.")
        categories = AwardConfiguration.effective(t)
        category = categories.find { |c| c["key"] == params[:award_key] }
        check!(category.present?, "Không tìm thấy hạng mục.")
        unless AwardConfiguration.manual?(category)
          confirm_auto_award!(t, categories, category)
          next
        end
        check!(%w[running settling finished].include?(t.status), "Hãy kết thúc giờ thi đấu trước khi xác nhận giải thủ công.")
        results = t.manual_award_results.deep_dup
        if params[:remove] == "true"
          results.delete(category["key"])
        else
          seat = parse_number(params[:seat])
          check!(seat.between?(1, t.capacity), "Ô nhận giải không hợp lệ.")
          recipient = AwardConfiguration.field(params[:recipient], 100)
          note = AwardConfiguration.field(params[:note], 500)
          if t.one_award_per_seat
            auto = automatic_awards(t, categories)
            used = effective_auto_results(t, categories, auto).values.filter_map { |r| r && r[:seat] }.uniq
            results.each { |key, row| used << row["seat"] if key != category["key"] }
            check!(!used.include?(seat), "Ô đã nhận một giải khác. Điều lệ mỗi ô chỉ nhận một giải.")
          end
          result = { "seat" => seat, "recipient" => recipient, "note" => note,
            "confirmed_at" => Time.current.iso8601, "confirmed_by_id" => current_user.id }
          if category["kind"] == "total"
            weight = parse_kg(params[:weight_kg])
            check!(weight.positive?, "Nhập tổng trọng lượng lớn hơn 0.")
            result["weight_grams"] = weight
          elsif %w[first last].include?(category["kind"]) && params[:caught_at].present?
            caught = parse_datetime(params[:caught_at])
            check!(caught >= t.starts_at && caught <= catch_cutoff(t) && caught <= Time.current, "Giờ lên cá phải trong thời gian thi đấu.")
            result["caught_at"] = caught.iso8601
          end
          results[category["key"]] = result
        end
        before = t.manual_award_results.deep_dup
        t.update!(manual_award_results: results)
        log_change!(t, "Cập nhật giải thủ công", before, results)
      end
      success
    rescue ArgumentError => e
      raise RuleViolation, e.message
    end

    def operators
      render json: { operators: operator_rows(@tournament) }
    end

    def operator_search
      q = params[:q].to_s.strip.delete_prefix("@")[0, 60].downcase
      return render json: { users: [] } if q.length < 2
      pattern = "#{ActiveRecord::Base.sanitize_sql_like(q)}%"
      users = User.where(active: true, staged: false).where("suspended_till IS NULL OR suspended_till <= ?", Time.current)
        .where("username_lower LIKE ?", pattern).where.not(id: [@tournament.owner_id, current_user.id])
        .where.not(id: @tournament.operators.select(:user_id)).where("id > 0").order(:username_lower).limit(10)
      render json: { users: users.map { |u| operator_identity(u) } }
    end

    def grant_operator
      granted = nil
      with_visible_tournament_lock do
        username = params[:username].to_s.strip.delete_prefix("@")[0, 100].downcase
        user = User.find_by(username_lower: username)
        check!(user && user.id.positive? && user.active? && !user.staged? && !user.suspended?, "Tài khoản không hợp lệ hoặc đang bị khóa.")
        check!(user.id != @tournament.owner_id && user.id != current_user.id, "Tài khoản này đã có quyền điều hành.")
        unless @tournament.operators.exists?(user_id: user.id)
          check!(@tournament.operators.count < 50, "Tối đa 50 người đồng điều hành.")
          @tournament.operators.create!(user: user, granted_by_id: current_user.id)
          log_change!(@tournament, "Cấp quyền đồng điều hành", {}, { username: user.username })
          granted = user
        end
      end
      # Notification is best-effort and outside the grant transaction. A retry does
      # not send a second message if the membership was already created.
      notified = nil
      if granted
        begin
          post = PostCreator.create!(Discourse.system_user,
            title: "SORAE TRỰC TIẾP: Bạn được cấp quyền đồng điều hành",
            raw: "Bạn đã được cấp quyền đồng điều hành chương trình trên Sorae.vn.\n\n[Đi tới bảng điều hành](/giai-dau?id=#{@tournament.id}&manage=true)",
            archetype: Archetype.private_message, target_users: granted.username)
          notified = post.present? && post.persisted?
        rescue StandardError => e
          Rails.logger.warn("Sorae operator notification failed: #{e.class}")
          notified = false
        end
      end
      render json: { operators: operator_rows(@tournament), notified: notified }
    end

    def revoke_operator
      with_visible_tournament_lock do
        row = @tournament.operators.find_by(user_id: params[:user_id])
        if row
          username = row.user&.username || row.user_id.to_s
          row.destroy!
          log_change!(@tournament, "Gỡ quyền đồng điều hành", { username: username }, {})
        end
      end
      render json: { operators: operator_rows(@tournament) }
    end

    def privacy
      with_visible_tournament_lock do
        t = @tournament
        mode = params[:mode].to_s
        check!(%w[public link private].include?(mode), "Chế độ không hợp lệ.")
        raw = JSON.parse(params[:fields].to_s)
        check!(raw.is_a?(Hash) && raw.keys.sort == Visibility::FIELDS.sort && raw.values.all? { |v| v == true || v == false }, "Cấu hình hiển thị không hợp lệ.")
        before = { mode: t.visibility_mode, fields: Visibility.flags(t) }
        token = mode == "link" ? (t.share_token.presence && params[:rotate] != "true" ? t.share_token : SecureRandom.hex(24)) : nil
        t.update!(visibility_mode: mode, visibility_fields: raw, share_token: token)
        log_change!(t, "Quyền hiển thị", before, { mode: mode, fields: raw })
      end
      success
    rescue JSON::ParserError
      raise RuleViolation, "Cấu hình hiển thị không hợp lệ."
    end

    def spontaneous_gift
      with_visible_tournament_lock do
        t = @tournament
        check!(t.status != "cancelled", "Chương trình đã hủy.")
        rows = t.spontaneous_gifts.deep_dup
        id = params[:gift_id].to_s
        row = rows.find { |g| g["id"] == id } if id.present?
        check!(row.present?, "Không tìm thấy Rung.") if id.present?
        before = row&.deep_dup || {}
        if params[:operation] == "cancel"
          check!(row && !row["delivered"] && !row["cancelled"], "Không thể hủy quà đã trao hoặc đã hủy.")
          row["cancel_reason"] = correction_reason!
          row["cancelled"] = true
        else
          check!(!row || !row["cancelled"], "Quà đã hủy.")
          kind = params[:kind].to_s
          check!(%w[pending cash gift secret].include?(kind), "Hình thức Rung không hợp lệ.")
          title = AwardConfiguration.field(params[:title], 100)
          check!(title.present?, "Nhập tên Rung.")
          value = AwardConfiguration.field(params[:value], 200) if kind != "pending"
          check!(value.present?, "Nhập mô tả phần thưởng.") if %w[cash gift].include?(kind)
          delivered = params[:delivered] == "true"
          check!(!delivered || kind != "pending", "Cần xác định phần thưởng trước khi trao.")
          if row.nil?
            seat = parse_number(params[:seat])
            check!(seat.between?(1, t.capacity), "Ô không hợp lệ.")
            check!(rows.length < 3000, "Đã đạt giới hạn Rung đột xuất.")
            person = t.seat_assignments.occupied.find_by(seat: seat)
            recipient = person&.angler_label.presence || AwardConfiguration.field(params[:recipient], 50)
            check!(person || recipient.present?, "Nhập tên người nhận nếu ô chưa có người.")
            row = { "id" => SecureRandom.uuid, "seat" => seat, "recipient" => recipient,
              "session_key" => person&.checked_in_at&.iso8601, "created_at" => Time.current.iso8601,
              "actor_id" => current_user.id }
            rows << row
          end
          check!(!row["delivered"] || delivered, "Không thể bỏ xác nhận quà đã trao.")
          row.merge!({ "title" => title, "kind" => kind, "value" => value, "public_value" => params[:public_value] == "true",
            "sponsor" => AwardConfiguration.field(params[:sponsor], 100), "note" => AwardConfiguration.field(params[:note], 250), "delivered" => delivered })
          row["delivered_at"] ||= Time.current.iso8601 if delivered
        end
        row["updated_by_id"] = current_user.id
        row["updated_at"] = Time.current.iso8601
        t.update!(spontaneous_gifts: rows)
        log_change!(t, "Rung đột xuất #{row['id']}", before, row)
      end
      success
    end

    # SORAE SAFE - independent moderation, including private programs and trash.
    def safe_admin
      raise Discourse::InvalidAccess unless site_admin?
      page = [params[:page].to_i, 1].max.clamp(1, 10_000)
      scope = Tournament.all
      state = params[:state].to_s
      scope = scope.where(safe_state: state) if Safe::STATES.include?(state)
      rows = scope.order(Arel.sql("CASE safe_state WHEN 'pending' THEN 0 WHEN 'suspended' THEN 1 WHEN 'changes' THEN 2 ELSE 3 END"), updated_at: :desc, id: :desc).offset((page - 1) * 30).limit(31).to_a
      audit_page = [params[:audit_page].to_i, 1].max.clamp(1, 10_000)
      audit_rows = SafeAudit.order(id: :desc).offset((audit_page - 1) * 50).limit(51).to_a
      reports = SafeAudit.where(operation: "report").order(Arel.sql("CASE WHEN EXISTS (SELECT 1 FROM sorae_safe_audits resolved WHERE resolved.operation = 'resolve_report' AND resolved.details ->> 'report_id' = sorae_safe_audits.id::text) THEN 1 ELSE 0 END"), id: :desc).limit(50)
      render json: {
        paused: SiteSetting.sorae_safe_paused, page: page, has_more: rows.size > 30, audit_page: audit_page, audit_more: audit_rows.size > 50,
        counts: Tournament.group(:safe_state).count,
        items: rows.first(30).map { |t| { id: t.id, title: t.title, pond_name: t.pond_name, pond_id: t.pond_id,
          owner_id: t.owner_id, owner: t.owner&.username, revoked: Safe.revoked?(t.owner_id), deleted: t.deleted_at.present?,
          safe: Safe.status(t, manage: true), snapshot: Safe.snapshot(t) } },
        reports: reports.map { |r| r.slice(:id, :tournament_id, :actor_id, :reason, :created_at, :details).merge(resolved: SafeAudit.where(operation: "resolve_report").where("details ->> 'report_id' = ?", r.id.to_s).exists?) },
        audit: audit_rows.first(50).map { |r| r.slice(:id, :tournament_id, :actor_id, :operation, :reason, :created_at, :details) }
      }
    end

    def safe_submit
      require_owner
      @tournament.with_lock do
        raise Discourse::NotFound if @tournament.deleted_at.present?
        raise Discourse::InvalidAccess unless owner_manager?(@tournament)
        Safe.check!(!@tournament.pond&.manager_archived?, "Hồ đã lưu trữ.")
        Safe.submit!(@tournament, current_user, params)
      end
      safe_notify_admins("Hồ sơ giải #{@tournament.id} vừa gửi duyệt. Vào SORAE SAFE để kiểm tra.")
      render json: { safe: Safe.status(@tournament, manage: true) }
    end

    def safe_review
      raise Discourse::InvalidAccess unless site_admin?
      t = Tournament.find(params[:id])
      t.with_lock { Safe.review!(t, current_user, params) }
      render json: { safe: Safe.status(t, manage: true) }
    end

    def safe_hold
      raise Discourse::InvalidAccess unless site_admin?
      t = Tournament.find(params[:id])
      reason = Safe.text!(params[:reason], "lý do lưu giữ", 1500)
      t.with_lock do
        Safe.check!(params[:revision].to_s == t.safe_revision.to_s, "Hồ sơ đã thay đổi. Tải lại.")
        Safe.check!(%w[true false].include?(params[:hold].to_s), "Trạng thái không hợp lệ.")
        Safe.hold!(t, current_user, params[:hold].to_s == "true", reason)
      end
      render json: { safe: Safe.status(t, manage: true) }
    end

    def safe_global
      raise Discourse::InvalidAccess unless site_admin?
      reason = Safe.text!(params[:reason], "lý do", 1500)
      Safe.check!(%w[true false].include?(params[:paused].to_s), "Trạng thái không hợp lệ.")
      paused = params[:paused].to_s == "true"
      SiteSetting.sorae_safe_paused = paused
      Safe.audit!(nil, current_user.id, paused ? "global_pause" : "global_resume", reason)
      success
    end

    def safe_restrict
      raise Discourse::InvalidAccess unless site_admin?
      user = User.find(params[:user_id])
      reason = Safe.text!(params[:reason], "lý do", 1500)
      Safe.check!(%w[true false].include?(params[:revoked].to_s), "Trạng thái không hợp lệ.")
      revoked = params[:revoked].to_s == "true"
      SafeRestriction.transaction do
        row = SafeRestriction.find_or_create_by!(user_id: user.id)
        row.with_lock do
          row.update!(revoked: revoked, reason: reason)
          if revoked
            Tournament.where(owner_id: user.id, safe_state: %w[pending approved]).order(:id).lock.each do |t|
              t.update!(safe_state: "changes", safe_digest: nil, safe_revision: t.safe_revision + 1, safe_reason: "Chủ giải bị khóa quyền tổ chức. Cần duyệt lại sau khi xử lý.")
              Safe.audit!(t, current_user.id, "organizer_revoked", reason)
            end
          end
          Safe.audit!(nil, current_user.id, revoked ? "revoke_organizer" : "restore_organizer", reason, { user_id: user.id })
        end
      end
      success
    end

    def safe_report
      t = @tournament
      RateLimiter.new(current_user, "sorae-safe-report", 5, 1.hour).performed!
      reason = Safe.text!(params[:reason], "nội dung phản ánh", 1500)
      t.with_lock do
        raise Discourse::NotFound unless t.deleted_at.nil? && Visibility.allowed?(t, params[:access])
        Safe.audit!(t, current_user.id, "report", reason, { state: t.safe_state })
        # Preserve evidence until a moderator resolves the report and releases the hold.
        unless t.safe_hold
          t.update!(safe_hold: true, safe_revision: t.safe_revision + 1)
          Safe.audit!(t, current_user.id, "report_hold", "Giữ dữ liệu khi nhận phản ánh")
        end
      end
      safe_notify_admins("Có phản ánh về giải ##{t.id}. Vào SORAE SAFE để xử lý.")
      success
    end

    def safe_resolve_report
      raise Discourse::InvalidAccess unless site_admin?
      report = SafeAudit.find_by!(id: params[:report_id], operation: "report")
      reason = Safe.text!(params[:reason], "kết quả xử lý", 1500)
      t = Tournament.find_by(id: report.tournament_id)
      Safe.check!(t.present?, "Không còn dữ liệu giải.")
      t.with_lock do
        Safe.check!(!SafeAudit.where(operation: "resolve_report").where("details ->> 'report_id' = ?", report.id.to_s).exists?, "Phản ánh đã xử lý.")
        Safe.audit!(t, current_user.id, "resolve_report", reason, { report_id: report.id })
      end
      success
    end

    private

    def safe_notify_admins(message)
      # Queue is authoritative; PM delivery failure cannot undo a submitted case.
      admins = User.where(admin: true, active: true, staged: false).where("id > 0").pluck(:username)
      return if admins.empty?
      PostCreator.create!(Discourse.system_user, title: "SORAE SAFE: Có hồ sơ cần xử lý", raw: "#{message}\n\n/giai-dau", archetype: Archetype.private_message, target_usernames: admins.join(","))
    rescue StandardError => e
      Rails.logger.warn("SORAE SAFE notification: #{e.class}")
    end

    def privacy_headers
      response.headers["Cache-Control"] = "private, no-store"
      response.headers["Referrer-Policy"] = "no-referrer"
    end

    def manager_access?
      defined?(::SoraeManager) && ::SoraeManager.respond_to?(:allowed?) && ::SoraeManager.allowed?(current_user)
    end

    def manager_only?
      SiteSetting.sorae_giai_dau_manager_only && SiteSetting.respond_to?(:sorae_manager_enabled) && SiteSetting.sorae_manager_enabled
    end

    def requested_manager_pond
      return nil if params[:manager_pond_id].blank?
      raise Discourse::InvalidAccess unless manager_access?
      scope = site_admin? ? Pond.all : Pond.where(owner_id: current_user.id)
      scope.find_by(id: params[:manager_pond_id]) || raise(Discourse::NotFound)
    end

    def management_view?(t)
      pond = requested_manager_pond
      if pond
        raise Discourse::NotFound unless t.pond_id == pond.id && t.owner_id == pond.owner_id
        return manager?(t)
      end
      !manager_only? && manager?(t)
    end

    def authorize_view!(t)
      # Owner preview of a private program requires the authorized Manager context.
      privileged = management_view?(t)
      # Existing management API mutations keep their role checks.
      privileged ||= !%w[index show slug_show pond_tournament].include?(action_name) && manager?(t)
      privileged = false if params[:tv] == "true"
      privileged = false if params[:view] == "public" && !Safe.allowed?(t)
      raise Discourse::NotFound unless privileged || Visibility.allowed?(t, params[:access])
    end

    def manager_links(t)
      return nil unless defined?(::SoraeManager::TournamentVisit) &&
        ActiveRecord::Base.connection.data_source_exists?("sorae_manager_tournament_visits")
      ::SoraeManager::TournamentVisit.where(tournament_id: t.id)
    end

    def manager_seat_linked?(t, seat)
      manager_links(t)&.where(seat: seat, released_at: nil)&.exists?
    end

    def manager_booking?(t, seat)
      return false unless defined?(::SoraeManager::Booking) &&
        ::SoraeManager::Booking.column_names.include?("tournament_id")
      ::SoraeManager::Booking.where(tournament_id: t.id, seat: seat, status: "reserved").exists?
    end

    def manager_catch_visit(t, seat, caught_at, from, until_time)
      links = manager_links(t)
      return nil unless links
      # A historical weigh-in may be attributed only when its entire confirmed interval
      # fits exactly one linked visit. Never guess across a seat turnover.
      lo = caught_at || from
      hi = caught_at || until_time
      return nil unless lo && hi
      matches = links.where(seat: seat).includes(:visit).select do |link|
        (link.released_at.nil? || hi <= link.released_at) &&
          link.visit.started_at <= lo
      end
      # Newly linked existing visits can report a catch from the physical session start
      # when the seat has only one historical link and no ambiguous earlier occupant.
      if matches.empty? && links.where(seat: seat).count == 1
        link = links.where(seat: seat, released_at: nil).first
        matches = [link] if link && link.visit.started_at <= lo
      end
      check!(matches.size <= 1, "Giờ cá lên trùng nhiều lượt câu. Chọn giờ chính xác.")
      check!(matches.present? || !manager_seat_linked?(t, seat), "Giờ lên cá không khớp lượt câu Manager.")
      matches.first&.visit_id
    end

    def associate_pond!(t)
      return if t.pond
      pond = Pond.where(owner_id: t.owner_id).where("LOWER(name) = ?", t.pond_name.downcase).first
      unless pond
        base = t.pond_name.tr("đĐ", "dD").parameterize.sub(/\Aho-cau-/, "")
        base = "ho-cau-#{base.presence || 'sorae'}"
        slug = base
        i = 1
        while Pond.exists?(slug: slug)
          i += 1
          slug = "#{base}-#{i}"
        end
        pond = Pond.create!(owner_id: t.owner_id, name: t.pond_name, address: t.address, slug: slug)
      end
      pond.with_lock do
        check!(!pond.manager_archived?, "Hồ đã lưu trữ. Khôi phục hồ trước.")
        t.update!(pond: pond)
      end
    end

    def gift_detail(t, manage)
      t.gift_programs.order(:id).includes(:grants, :photo_upload).map do |p|
        grants = p.grants.to_a
        delivered = grants.count(&:delivered_at)
        { id: p.id, title: p.title, reward: p.reward, species: (p.species if manage), photo_url: (Discourse.store.cdn_url(p.photo_upload.url) if p.photo_upload && !p.photo_upload.secure?), starts_at: datetime_local(p.starts_at), ends_at: datetime_local(p.ends_at),
          starts_label: datetime_display(p.starts_at), ends_label: datetime_display(p.ends_at), stock: p.stock,
          remaining: p.stock && [p.stock - grants.size, 0].max, allocated: grants.size, delivered: delivered,
          stopped: p.stopped_at.present?, confirmed_cutoff: (datetime_local([p.ends_at, p.stopped_at, catch_cutoff(t)].compact.min) if manage), status: (p.stopped_at ? "Đã dừng" : Time.current >= p.ends_at ? "Hết giờ" : p.paused? ? "Tạm dừng" : Time.current < p.starts_at ? "Sắp diễn ra" : p.stock && grants.size >= p.stock ? "Hết quà" : "Đang diễn ra"),
          grants: (manage ? grants.sort_by(&:id) : grants.select(&:approved).sort_by(&:id).last(50)).map { |g|
            { id: g.id, seat: g.seat, approved: g.approved, delivered: g.delivered_at.present?, fish_count: g.fish_ids.size }
              .merge(manage ? { time_label: datetime_display(g.created_at) } : {})
          }
        }.merge(manage ? {
          can_pause: %w[open running].include?(t.status) && Time.current >= p.starts_at && Time.current < [p.ends_at, t.ends_at].min && !p.stopped_at && !p.paused? && !p.permanently_stopped,
          can_resume: %w[open running].include?(t.status) && Time.current < [p.ends_at, t.ends_at].min && !p.permanently_stopped && (p.paused? || p.stopped_at.present?),
          can_edit: grants.empty?, min_weight_kg: (p.min_weight_grams / 1000.0).to_s,
          fish_per_gift: p.fish_per_gift, seat_limit: p.seat_limit, manual: p.manual, stackable: p.stackable,
          pending_approval: grants.count { |g| !g.delivered_at && !g.approved },
          pending_delivery: grants.count { |g| !g.delivered_at && g.approved },
        } : {})
      end
    end

    def operation_statistics(t, manage)
      return {} unless manage
      { occupied: t.seat_assignments.occupied.count, reservations: t.seat_assignments.where(reserved: true).count,
        valid_weighings: t.weighings.valid_records.count, total_grams: combined_total_grams(t),
        gift_count: GiftGrant.where(gift_program_id: t.gift_programs.select(:id)).count }
    end

    def transition_live!(target)
      case target
      when "running"
        check!(@tournament.status == "open", "Giải đã được bắt đầu hoặc đã kết thúc.")
        @tournament.update!(status: "running", actual_started_at: Time.current)
        log_change!(@tournament, "Bắt đầu giờ thi đấu", { status: "open" }, { status: "running" })
      when "settling"
        check!(@tournament.status == "running", "Giải chưa bắt đầu hoặc đang tổng kết.")
        if Time.current < @tournament.ends_at
          check!(params[:early_confirm] == "true", "Xác nhận kết thúc giờ thi đấu sớm.")
        end
        @tournament.update!(status: "settling", stopped_at: [Time.current, @tournament.ends_at].min)
        @tournament.weighings.eligible.where("COALESCE(catch_confirmed_until, caught_at, weighed_at) > ?", @tournament.stopped_at).update_all(qualified: false, qualification_note: "Ngoài thời gian tính giải", updated_at: Time.current)
        GiftAllocation.refresh!(@tournament)
        log_change!(@tournament, "Kết thúc giờ thi đấu", { status: "running" }, { status: "settling", stopped_at: @tournament.stopped_at.iso8601 })
      when "finished"
        check!(@tournament.status == "settling", "Hãy kết thúc giờ thi đấu trước khi trao giải.")
        finalize_auto_awards!(@tournament) if @tournament.competition?
        @tournament.update!(status: "finished", published_at: Time.current)
        log_change!(@tournament, "Trao giải và công bố", { status: "settling" }, { status: "finished", published_at: @tournament.published_at.iso8601 })
      when "cancelled"
        check!(@tournament.status == "open", "Chỉ hủy giải chưa bắt đầu.")
        @tournament.update!(status: "cancelled")
      else
        raise RuleViolation, "Trạng thái không hợp lệ cho giải trực tiếp."
      end
    end

    def require_registered_mode
      check!(!@tournament.live?, "Giải LIVE do chủ hồ trực tiếp điều hành; không cần đăng ký tài khoản.")
    end

    def require_live_mode
      check!(@tournament.live?, "Chức năng này chỉ dành cho giải trực tiếp.")
    end

    def parse_kg(value)
      check!(value.is_a?(String) || value.is_a?(Numeric), "Trọng lượng không hợp lệ.")
      str = value.to_s.tr(",", ".")
      check!(/\A\d{1,4}(?:\.\d{1,3})?\z/.match?(str), "Nhập kg, tối đa 3 chữ số thập phân.")
      grams = (BigDecimal(str) * 1000).to_i
      check!(grams <= 1_000_000, "Trọng lượng tối đa 1.000 kg.")
      grams
    end

    def catch_cutoff(t)
      t.stopped_at ? [t.stopped_at, t.ends_at].min : t.ends_at
    end

    def validate_check_in_window!(t, start_at)
      if t.status == "settling" || (t.status == "running" && Time.current >= catch_cutoff(t))
        check!(start_at >= t.starts_at && start_at <= catch_cutoff(t), "Hãy nhập giờ nhận ô thực tế trong thời gian thi đấu.")
      end
    end

    # Historical participation is not an active fishing session. This runs under
    # the same tournament lock/transaction as other seat and fish changes.
    def late_supplement_allowed?(t)
      t.status == "settling" || (t.status == "running" && Time.current >= catch_cutoff(t))
    end

    def supplement_seat!(t, seat, label:, start_at:, confirmed:, expected_reserved: nil)
      check!(late_supplement_allowed?(t), "Chỉ bổ sung ô sau khi hết giờ hoặc đang tổng kết.")
      check!(confirmed == "true", "Hãy xác nhận cần thủ đã tham gia trong thời gian quy định.")
      label = label.to_s.strip.presence
      check!(label.nil? || label.length <= 50, "Tên hiển thị tối đa 50 ký tự.")
      start_at = start_at.present? ? parse_datetime(start_at) : nil
      if start_at
        validate_check_in_window!(t, start_at)
        check!(start_at <= Time.current, "Giờ nhận ô thực tế không thể ở tương lai.")
      end
      existing = t.seat_events.find_by(action: "supplement", seat: seat)
      if existing
        check!(existing.angler_label == label && existing.session_starts_at == start_at,
          "Ô đã được bổ sung. Kiểm tra lịch sử ô trước khi tiếp tục.")
        return existing
      end
      row = t.seat_assignments.find_by(seat: seat)
      check!(!row&.occupied?, "Ô đã được nhận. Có thể báo cá trực tiếp.")
      unless expected_reserved.nil?
        check!((!!row&.reserved?) == (expected_reserved == "true"), "Trạng thái đặt ô đã thay đổi. Kiểm tra lại.")
      end
      event = t.seat_events.create!(action: "supplement", seat: seat, angler_label: label,
        actor_id: current_user.id, session_starts_at: start_at, session_ends_at: nil)
      # Unique physical seats, not number of logs or sessions. Never lower a
      # previously entered total or count a reservation twice.
      participants = t.seat_events.where(action: %w[check_in move new_session supplement]).pluck(:seat, :target_seat).flatten.compact
      count = (participants + t.seat_assignments.booked.pluck(:seat)).uniq.length
      t.update!(manual_count: count) if count > t.manual_count
      event
    end

    def quick_check_in!(t, seat)
      row = t.seat_assignments.find_or_initialize_by(seat: seat)
      # Don't overwrite a different operator's check-in/reservation change.
      check!(!row.occupied?, "Ô vừa được nhận bởi người khác. Đóng tùy chọn nhận ô nhanh và kiểm tra lại.")
      check!(row.reserved? == (params[:quick_reserved] == "true"), "Trạng thái đặt ô đã thay đổi. Kiểm tra lại trước khi nhận ô.")
      start_at = parse_datetime(params[:quick_start])
      check!(start_at <= Time.current + 60, "Giờ nhận ô thực tế không thể ở tương lai.")
      end_at = params[:quick_end].present? ? parse_datetime(params[:quick_end]) : nil
      label = AwardConfiguration.field(params[:quick_name], 50)
      validate_session!(start_at, end_at) if end_at
      validate_check_in_window!(t, start_at)
      row.update!(occupied: true, reserved: false, reservation_name: nil, reservation_at: nil, reservation_note: nil,
        angler_label: label, checked_in_at: Time.current, checked_out_at: nil, updated_by_id: current_user.id,
        session_starts_at: start_at, session_ends_at: end_at)
      count = t.seat_assignments.booked.count
      t.update!(manual_count: count) if count > t.manual_count
      t.seat_events.create!(action: "check_in", seat: seat, angler_label: label, actor_id: current_user.id,
        session_starts_at: start_at, session_ends_at: end_at)
    end

    def recording_weight!(t, raw)
      if raw.blank?
        check!(t.recording_mode != "weight", "Hãy nhập trọng lượng cá.")
        return nil
      end
      check!(t.recording_mode != "count", "Chương trình chỉ ghi nhận số lượng.")
      grams = parse_kg(raw)
      check!(grams.between?(1, 1_000_000), "Trọng lượng phải từ 0,001 đến 1.000 kg.")
      grams
    end

    def qualification_note(t, species, grams, weighed_at = nil, minimum: t.min_weight_grams)
      return "Ngoài thời gian tính giải" if weighed_at && (weighed_at < t.starts_at || weighed_at > catch_cutoff(t))
      return nil unless t.competition?
      if SpeciesMatch.names(t.qualifying_species).any?
        return "Chờ xác định loại cá" unless SpeciesMatch.known?(species)
        return "Không thuộc loại cá tính giải" unless SpeciesMatch.allowed?(t.qualifying_species, species)
      end
      return "Chờ cân để xét điều kiện" if grams.nil? && minimum.positive?
      return "Chưa đạt trọng lượng tối thiểu" if grams && grams < minimum
      nil
    end

    def most_qualification_note(t, r, category)
      return "Ngoài thời gian tính giải" unless r.within_catch_window?(t.starts_at, catch_cutoff(t))
      minimum = category["min_weight_grams"] || t.min_weight_grams
      scope = category["species_scope"] || "common"
      if scope == "common"
        note = record_qualification_note(t, r, minimum: minimum)
        return note if note
      end
      filter = category["species"] unless scope == "all"
      unless SpeciesMatch.allowed?(filter, r.species)
        return SpeciesMatch.known?(r.species) ? "Không thuộc loại cá tính đầu cá" : "Chờ xác định loại cá"
      end
      return "Chờ cân để xét điều kiện đầu cá" if minimum.positive? && r.weight_grams.nil?
      return "Chưa đạt trọng lượng tối thiểu tính đầu cá" if r.weight_grams && r.weight_grams < minimum
      nil
    end

    def bulk_residual!(grams, weights)
      BulkWeight.residual_for(grams, weights)
    rescue ArgumentError => e
      raise RuleViolation, e.message
    end

    def bulk_group_for(t, id)
      t.bulk_weights.valid_records.detect { |g| g.fish_ids.include?(id) }
    end

    def bulk_weight_row(g, manage)
      row = { id: g.id, seat: g.seat, fish_count: g.fish_ids.length, weight_grams: g.weight_grams,
        residual_grams: g.residual_grams, time_label: datetime_display(g.weighed_at), voided: g.voided_at.present? }
      row.merge!(fish_ids: g.fish_ids, void_reason: g.void_reason) if manage
      row
    end

    def combined_total_grams(t)
      t.weighings.valid_records.sum(:weight_grams) + t.bulk_weights.valid_records.sum(:residual_grams)
    end

    def record_qualification_note(t, r, minimum: t.min_weight_grams)
      return "Ngoài thời gian tính giải" unless r.within_catch_window?(t.starts_at, catch_cutoff(t))
      qualification_note(t, r.species, r.weight_grams, nil, minimum: minimum)
    end

    # Use Discourse's uploader instead of storing images in custom DB rows.
    # Raw input is bounded, validated and accepted only in manager-only weigh action.
    def receive_photo(data)
      return nil if data.blank?
      check!(data.is_a?(String) && data.bytesize <= 4_200_000, "Ảnh tối đa 3 MB.")
      match = /\Adata:image\/(jpeg|png|webp);base64,([A-Za-z0-9+\/]+={0,2})\z/.match(data)
      check!(match, "Chỉ chấp nhận ảnh JPEG, PNG hoặc WebP.")
      bytes = Base64.strict_decode64(match[2])
      check!(bytes.bytesize.between?(1, 3 * 1024 * 1024), "Ảnh tối đa 3 MB.")
      kind = match[1]
      valid_signature =
        case kind
        when "jpeg" then bytes.start_with?("\xFF\xD8\xFF".b)
        when "png" then bytes.start_with?("\x89PNG\r\n\x1A\n".b)
        when "webp" then bytes.start_with?("RIFF") && bytes.byteslice(8, 4) == "WEBP"
        end
      check!(valid_signature, "Tệp ảnh không hợp lệ.")
      RateLimiter.new(current_user, "sorae-live-photo", 15, 1.minute).performed!
      ext = kind == "jpeg" ? "jpg" : kind
      Tempfile.create(["sorae-can-ca", ".#{ext}"], binmode: true) do |file|
        file.write(bytes)
        file.rewind
        upload = ::UploadCreator.new(file, "sorae-can-ca.#{ext}", type: "composer", for_private_message: false).create_for(current_user.id)
        check!(upload.persisted? && upload.errors.empty? && upload.width.to_i > 0 && upload.height.to_i > 0, "Không tải được ảnh. Kiểm tra giới hạn tải ảnh của diễn đàn.")
        check!(!upload.secure?, "Ảnh này ở chế độ upload bảo mật; ảnh giải trực tiếp hiện chỉ hỗ trợ ảnh công khai.")
        upload
      end
    rescue ArgumentError
      raise RuleViolation, "Ảnh không hợp lệ."
    end

    def require_active_user
      ensure_logged_in
      raise Discourse::InvalidAccess if !current_user.active? || current_user.suspended? || current_user.staged?
    end

    def can_create?
      return false unless active_member?
      return true if current_user.admin?
      return manager_access? if manager_only? || params[:manager_pond_id].present?
      group = Group.find_by(name: SiteSetting.sorae_giai_dau_nhom_chu_ho)
      group.present? && GroupUser.exists?(group_id: group.id, user_id: current_user.id)
    end

    def active_member?
      current_user.present? && current_user.active? && !current_user.staged? && !current_user.suspended?
    end

    def owner_manager?(t)
      active_member? && (current_user.admin? || (t.owner_id == current_user.id && can_create?))
    end

    def manager?(t)
      owner_manager?(t) || (!manager_only? && active_member? && t.operators.exists?(user_id: current_user.id))
    end

    def managed_scope(scope)
      return scope.none unless active_member?
      owned = can_create? ? scope.where(owner_id: current_user.id) : scope.none
      owned.or(scope.where(id: Operator.where(user_id: current_user.id).select(:tournament_id)))
    end

    def operator_identity(user)
      { id: user.id, username: user.username, avatar_url: owner_info(user)[:avatar_url] }
    end

    def operator_rows(t)
      t.operators.includes(:user).order(:id).filter_map { |row| operator_identity(row.user) if row.user }
    end

    def require_owner
      raise Discourse::InvalidAccess unless owner_manager?(@tournament)
    end

    def site_admin?
      active_member? && current_user.admin?
    end

    def with_visible_tournament_lock
      @tournament.with_lock do
        raise Discourse::NotFound if @tournament.deleted_at.present?
        check!(!@tournament.pond&.manager_archived?, "Hồ đã lưu trữ. Khôi phục hồ trước khi chỉnh sửa.")
        # Recheck after the lock: another manager may have revoked the grant.
        raise Discourse::InvalidAccess unless manager?(@tournament)
        require_owner if %w[destroy privacy copy recurrence grant_operator revoke_operator].include?(action_name)
        safe_config = %w[update update_info most_criteria gift_program add_media remove_media spontaneous_gift].include?(action_name)
        safe_cleanup = (action_name == "transition" && params[:target] == "cancelled") ||
          (action_name == "gift_program" && %w[stop pause].include?(params[:operation])) ||
          %w[withdraw manual_withdraw].include?(action_name)
        safe_admin_actions = %w[destroy copy privacy recurrence grant_operator revoke_operator].include?(action_name)
        if safe_config
          Safe.check!(@tournament.safe_state != "suspended" || safe_cleanup, "Giải đang đình chỉ. Không sửa hồ sơ trước khi quản trị viên xử lý.")
          Safe.guard!(@tournament) if action_name == "gift_program" && params[:operation] == "resume"
          before_safe = Safe.snapshot(@tournament)
          if action_name == "spontaneous_gift" && params[:delivered] == "true"
            Safe.guard!(@tournament)
            Safe.check!(@tournament.safe_declaration["spontaneous"].present? && @tournament.safe_declaration["reward_type"] != "none", "Chưa khai báo Rung/quà đột xuất trong hồ sơ duyệt.")
          end
        elsif !safe_cleanup && !safe_admin_actions
          Safe.check!(!Safe.revoked?(current_user.id), "Tài khoản đã bị khóa điều hành giải.")
          Safe.guard!(@tournament)
        end
        yield
        if before_safe
          if action_name == "spontaneous_gift" && params[:delivered] == "true"
            Safe.check!(before_safe == Safe.snapshot(@tournament), "Lưu Rung/quà trước, gửi duyệt lại rồi mới xác nhận trao.")
          end
          Safe.invalidate!(@tournament, current_user.id, before_safe)
        end
        if %w[gift_program add_media remove_media decision draw].include?(action_name)
          action_labels = { "gift_program" => "Quản lý chương trình quà", "add_media" => "Thêm ảnh", "remove_media" => "Gỡ ảnh", "decision" => "Duyệt đăng ký", "draw" => "Bốc thăm" }
          log_change!(@tournament, action_labels.fetch(action_name), {}, { seat: params[:seat], gift_id: params[:gift_id], operation: params[:operation], operation_at: Time.current.iso8601(6) }.compact)
        end
      end
    end

    # Never drop a numbered seat with recorded occupancy, a weigh-in, or a registered
    # participant. Schedule edits retain catches and recalculate time eligibility.
    def fixed_manager_fields!(t, attrs)
      return unless t.manager_managed?
      check!(!attrs.key?(:capacity) || attrs[:capacity].to_i == t.capacity, "Sơ đồ dùng chung với Manager. Không đổi số ô trong giải.")
      check!(!attrs.key?(:mode) || attrs[:mode] == "live", "Không đổi chế độ của chương trình đã dùng Manager.")
      attrs[:pond_name] = t.pond.name if attrs.key?(:pond_name)
      attrs[:address] = t.pond.address if attrs.key?(:address)
    end

    def validate_schedule_changes!(attrs)
      fixed_manager_fields!(@tournament, attrs)
      t = @tournament
      schedule_changed = [:starts_at, :ends_at, :capacity].any? { |key| attrs.key?(key) && attrs[key] != t.public_send(key) }
      return unless schedule_changed
      if attrs.key?(:capacity) && attrs[:capacity] != t.capacity
        minimum = [
          t.manual_count, t.approved.count, t.registrations.maximum(:seat),
          t.seat_assignments.maximum(:seat), t.seat_events.maximum(:seat),
          t.seat_events.maximum(:target_seat), t.weighings.maximum(:seat),
          *t.manual_award_results.values.map { |r| r["seat"] },
          *t.confirmed_auto_awards.values.filter_map { |r| r.dig("result", "seat") },
        ].compact.max || 0
        check!(attrs[:capacity] >= minimum, "Không thể giảm số ô xuống dưới #{minimum} vì đã có dữ liệu đặt chỗ, nhận ô hoặc kết quả.")
      end
      if attrs.key?(:starts_at) || attrs.key?(:ends_at)
        starts_at = attrs.fetch(:starts_at, t.starts_at)
        ends_at = attrs.fetch(:ends_at, t.ends_at)
        check!(ends_at > starts_at, "Giờ kết thúc phải sau giờ bắt đầu.")

      end
    end

    def check_manager_reward_fish!(fish)
      return unless defined?(::SoraeManager::Catch) && ::SoraeManager::Catch.column_names.include?("live_weighing_id")
      check!(!::SoraeManager::Catch.where(live_weighing_id:fish.id,voided_at:nil).exists?,
        "Cá đã liên kết lật vợt/khuyên. Đối soát khoản thưởng và bản ghi quản lý cá trước khi sửa/hủy.")
    end

    def correction_reason!
      reason = params[:reason].to_s.strip
      check!(reason.length.between?(3, 200), "Nhập lý do đính chính (3–200 ký tự).")
      reason
    end

    def snapshot_event(t)
      t.attributes.slice("title", "pond_name", "address", "fishing_type", "fee_text", "fee_vnd", "capacity",
        "rules", "rules_blocks", "rules_markdown", "prizes", "prizes_markdown", "award_categories", "award_biggest", "award_smallest",
        "seat_warning_minutes", "mode", "recording_mode", "qualifying_species", "min_weight_grams", "one_award_per_seat", "photo_required")
        .merge("starts_at" => t.starts_at.iso8601, "ends_at" => t.ends_at.iso8601)
    end

    def snapshot_weighing(r)
      r.attributes.slice("seat", "weight_grams", "species", "weigh_note", "qualified", "qualification_note", "void_reason", "photo_upload_id")
         .merge("caught_at" => (r.caught_at || (r.weighed_at unless r.confirmed_window?))&.iso8601,
           "catch_confirmed_from" => r.catch_confirmed_from&.iso8601, "catch_confirmed_until" => r.catch_confirmed_until&.iso8601, "weighed_at" => r.weighed_at.iso8601, "voided_at" => r.voided_at&.iso8601)
    end

    def log_change!(t, action, before, after, reason = nil)
      before = before.stringify_keys
      after = after.stringify_keys
      changed = (before.keys | after.keys).select { |key| before[key] != after[key] }
      return if changed.empty?
      t.change_logs.create!(action: action, actor_id: current_user.id, reason: reason,
        before_data: before.slice(*changed), after_data: after.slice(*changed))
    end

    def log_event_edit!(t, before)
      after = snapshot_event(t)
      log_change!(t, "Chỉnh sửa thông tin giải", before, after)
      return unless t.live? && %w[starts_at ends_at qualifying_species min_weight_grams recording_mode one_award_per_seat].any? { |key| before[key] != after[key] }
      if t.stopped_at && before["ends_at"] == t.stopped_at.iso8601 && before["ends_at"] != after["ends_at"]
        t.update!(stopped_at: [t.ends_at, Time.current].min)
      end
      changed = 0
      t.weighings.find_each do |r|
        note = record_qualification_note(t, r)
        next if r.qualified == note.nil? && r.qualification_note == note
        r.update!(qualified: note.nil?, qualification_note: note)
        changed += 1
      end
      log_change!(t, "Tính lại điều kiện theo thời gian", { affected: 0 }, { affected: changed }) if changed > 0
      reconcile_manual_awards!(t)
      GiftAllocation.refresh!(t)
    end

    def reconcile_manual_awards!(t)
      return if !t.live? || !t.competition? || !t.one_award_per_seat || t.manual_award_results.blank?
      categories = AwardConfiguration.effective(t)
      auto = automatic_awards(t, categories)
      used = effective_auto_results(t, categories, auto).values.filter_map { |r| r && r[:seat] }.uniq
      before = t.manual_award_results.deep_dup
      remaining = before.reject { |_key, result| used.include?(result["seat"]) }
      return if remaining == before
      t.update!(manual_award_results: remaining)
      log_change!(t, "Gỡ giải thủ công bị trùng ô", before, remaining, "Bảng xếp hạng tự động đã thay đổi; cần xác nhận lại.")
    end

    def change_log_detail(t)
      presenter = AuditPresentation.new(t.live? ? AwardConfiguration.effective(t) : [], t.gift_programs.pluck(:id, :title).to_h)
      t.change_logs.includes(:actor).order(id: :desc).limit(50).map do |log|
        presenter.entry(log, datetime_display(log.created_at))
      end
    end

    def cleanup_prize_photos!(t)
      keys = t.live? ? AwardConfiguration.effective(t).map { |c| c["key"] } : []
      scope = t.media_items.where(kind: "prize_photo")
      keys.empty? ? scope.destroy_all : scope.where.not(award_key: keys).destroy_all
    end

    # Structured, allowlisted rich rules: never store user HTML/JS or remote URLs.
    # Images use their own tournament-scoped upload references; the data URL is
    # transient and is never part of the persistent JSON.
    def apply_rules_editor!(t)
      raw = params.dig(:tournament, :rules_editor_json)
      if raw.nil?
        if t.rules_blocks.present? && (t.saved_change_to_rules? || t.saved_change_to_rules_markdown?)
          t.update!(rules_blocks: nil)
          t.media_items.where(kind: "rule_photo").destroy_all
        end
        return
      end
      check!(raw.is_a?(String) && raw.bytesize <= 2_100_000, "Nội dung hoặc ảnh điều lệ quá lớn.")
      blocks = JSON.parse(raw)
      check!(blocks.is_a?(Array) && blocks.length.between?(1, 40), "Điều lệ tối đa 40 đoạn.")
      check!(blocks.all? { |b| b.is_a?(Hash) && %w[text image].include?(b["type"]) }, "Định dạng điều lệ không hợp lệ.")
      check!(blocks.count { |b| b["type"] == "image" } <= 4, "Điều lệ tối đa 4 ảnh.")
      used = []
      normalized = blocks.map do |block|
        if block["type"] == "text"
          content = block["text"]
          check!(content.is_a?(String) && content.length <= 10_000, "Nội dung điều lệ không hợp lệ.")
          size = %w[small normal large headline].include?(block["size"]) ? block["size"] : "normal"
          color = %w[default teal red blue amber green].include?(block["color"]) ? block["color"] : "default"
          align = %w[left center right].include?(block["align"]) ? block["align"] : "left"
          { "type" => "text", "text" => content, "size" => size, "color" => color, "align" => align,
            "bold" => block["bold"] == true, "italic" => block["italic"] == true, "underline" => block["underline"] == true }
        else
          caption = AwardConfiguration.field(block["caption"], 200)
          if block["data"].present?
            check!(block["data"].is_a?(String) && block["data"].bytesize <= 450_000, "Ảnh điều lệ quá lớn.")
            upload = receive_photo(block["data"])
            check!(upload.present?, "Ảnh điều lệ không hợp lệ.")
            media = t.media_items.create!(kind: "rule_photo", upload: upload, created_by_id: current_user.id)
          else
            check!(block["media_id"].is_a?(Integer) && block["media_id"] > 0, "Mã ảnh điều lệ không hợp lệ.")
            media = t.media_items.where(kind: "rule_photo").find_by(id: block["media_id"])
            check!(media.present?, "Ảnh điều lệ không thuộc giải này.")
          end
          check!(!used.include?(media.id), "Không dùng trùng ảnh trong điều lệ.")
          used << media.id
          { "type" => "image", "media_id" => media.id, "caption" => caption }
        end
      end
      plain = normalized.filter_map { |block| block["text"] if block["type"] == "text" }.join("\n\n")
      check!(plain.present? && plain.length <= 10_000, "Nhập điều lệ bằng chữ (tối đa 10.000 ký tự).")
      t.update!(rules: plain, rules_blocks: normalized, rules_markdown: false)
      t.media_items.where(kind: "rule_photo").where.not(id: used).destroy_all
    rescue JSON::ParserError
      raise RuleViolation, "Dữ liệu điều lệ không hợp lệ."
    end

    def rules_detail(t)
      return nil if t.rules_blocks.blank?
      media = t.media_items.where(kind: "rule_photo").includes(:upload).index_by(&:id)
      t.rules_blocks.filter_map do |block|
        next block if block["type"] == "text"
        item = media[block["media_id"]]
        next unless item&.upload && !item.upload.secure?
        block.merge("url" => Discourse.store.cdn_url(item.upload.url))
      end
    end

    def require_manager
      raise Discourse::InvalidAccess unless manager?(@tournament)
    end

    def load_tournament
      @tournament = Tournament.visible.find_by(id: params[:id])
      raise Discourse::NotFound unless @tournament
      authorize_view!(@tournament) unless manager?(@tournament)
    end

    def registration
      r = @tournament.registrations.find_by(id: params[:registration_id])
      raise Discourse::NotFound unless r
      r
    end

    def check!(condition, message)
      raise RuleViolation, message unless condition
    end

    def parse_number(value)
      check!(value.is_a?(String) || value.is_a?(Integer), "Số không hợp lệ.")
      check!(/\A\d{1,10}\z/.match?(value.to_s), "Vui lòng nhập số nguyên không âm.")
      Integer(value.to_s, 10)
    end

    def parse_datetime(value)
      check!(value.is_a?(String) && /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}\z/.match?(value), "Thời gian không hợp lệ.")
      Time.iso8601("#{value}:00+07:00")
    end

    def validate_session!(start_at, end_at)
      check!(start_at && end_at && end_at > start_at, "Giờ hết ca phải sau giờ bắt đầu.")
      check!(end_at - start_at <= 72.hours, "Một ca/nối ca tối đa 72 giờ.")
    end

    def tournament_params
      p = params.require(:tournament).permit(
        :title, :pond_name, :address, :fishing_type, :starts_at, :ends_at,
        :fee_vnd, :fee_text, :capacity, :rules, :rules_markdown, :prizes, :prizes_markdown, :mode, :program_kind, :recording_mode,
        :award_biggest, :award_smallest, :award_mode, :qualifying_species,
        :min_weight_kg, :one_award_per_seat, :photo_required, :seat_warning_minutes, :award_categories_json, :rules_editor_json,
      )
      attrs = p.to_h.symbolize_keys
      attrs.delete(:rules_editor_json)
      attrs[:starts_at] = parse_datetime(p[:starts_at])
      attrs[:ends_at] = parse_datetime(p[:ends_at])
      # Older clients/specs may still send the integer fee. Text overrides display only.
      attrs[:fee_vnd] = p[:fee_vnd].present? ? parse_number(p[:fee_vnd]) : (p.key?(:fee_text) ? 0 : (@tournament&.fee_vnd || 0))
      attrs[:fee_text] = p[:fee_text].to_s.strip.presence if p.key?(:fee_text)
      attrs[:mode] = p[:mode].presence || @tournament&.mode || "registered"
      attrs[:program_kind] = attrs[:mode] == "live" ? (p[:program_kind].presence || @tournament&.program_kind || "tournament") : "tournament"
      attrs[:recording_mode] = attrs[:mode] == "live" ? (p[:recording_mode].presence || @tournament&.recording_mode || "weight") : "weight"
      attrs[:min_weight_grams] = parse_kg(p[:min_weight_kg].presence || "0")
      check!(attrs[:recording_mode] != "count" || attrs[:min_weight_grams].zero?, "Chế độ số lượng không áp dụng trọng lượng tối thiểu chung.")
      attrs.delete(:min_weight_kg)
      attrs[:award_mode] = p[:award_mode].presence || "both"
      attrs[:one_award_per_seat] = p.key?(:one_award_per_seat) ? p[:one_award_per_seat] == "true" : true
      attrs[:photo_required] = p[:photo_required] == "true"
      attrs[:capacity] = parse_number(p[:capacity])
      attrs[:seat_warning_minutes] = parse_number(p[:seat_warning_minutes]) if p.key?(:seat_warning_minutes)
      if p.key?(:award_categories_json)
        check!(attrs[:mode] == "live", "Hạng mục này chỉ dành cho giải trực tiếp.")
        attrs.merge!(award_config_attrs(parse_award_config(p[:award_categories_json])))
      elsif @tournament && @tournament.award_categories.present?
        # An older client cannot inadvertently replace a new-format scoring configuration.
        attrs[:award_mode] = @tournament.award_mode
        attrs[:award_biggest] = @tournament.award_biggest
        attrs[:award_smallest] = @tournament.award_smallest
      end
      if attrs[:mode] != "live" || attrs[:program_kind] != "tournament"
        attrs[:award_categories] = nil
        attrs[:manual_award_results] = {}
      end
      attrs.delete(:award_categories_json)
      if attrs[:recording_mode] == "count" && attrs[:program_kind] == "tournament"
        categories = attrs[:award_categories] || @tournament&.award_categories
        check!(categories.present? && categories.none? { |c| !AwardConfiguration.manual?(c) && (%w[biggest smallest total nearest].include?(c["kind"]) || (c["min_weight_grams"] || 0).positive?) }, "Chế độ số lượng chỉ dùng hạng mục không yêu cầu cân; chọn kết hợp nếu có giải theo trọng lượng.")
      end
      attrs
    end

    def parse_award_config(raw)
      AwardConfiguration.parse(raw).map do |row|
        if AwardConfiguration::MANUAL_CONFIRM.include?(row["kind"]) && @tournament&.status != "finished"
          row["decision_mode"] = "manual"
        end
        row
      end
    rescue ArgumentError => e
      raise RuleViolation, e.message
    end

    def award_config_attrs(categories)
      biggest = categories.find { |c| c["kind"] == "biggest" }
      smallest = categories.find { |c| c["kind"] == "smallest" }
      # award_mode is retained for compatibility with the old database constraint.
      mode = biggest && smallest ? "both" : (smallest ? "smallest" : "biggest")
      { award_categories: categories, award_mode: mode,
        award_biggest: biggest && biggest["prize"], award_smallest: smallest && smallest["prize"] }
    end

    # Award ranking is derived from confirmed, qualifying, non-void fish, independently of occupancy.
    # Fixed order maintains the original preference of the largest award.
    def automatic_awards(t, categories, eligible = t.weighings.eligible)
      records = eligible.includes(:photo_upload).to_a
      all_records = t.weighings.valid_records.includes(:photo_upload).to_a
      reserved = categories.select { |c| AwardConfiguration::MANUAL_CONFIRM.include?(c["kind"]) && AwardConfiguration.manual?(c) }.filter_map { |c| t.manual_award_results.dig(c["key"], "seat") }
      used = t.one_award_per_seat ? reserved.uniq : []
      results = {}
      winners = {}
      priority = AwardConfiguration::AUTOMATIC.keys
      time = ->(r) { r.caught_at || r.weighed_at }
      categories.reject { |c| AwardConfiguration.manual?(c) }.sort_by { |c| [c["priority"] || priority.index(c["kind"]) + 1, categories.index(c)] }.each do |category|
        kind = category["kind"]
        species = category["species"].to_s
        pool = if kind == "most"
          all_records.select { |r| most_qualification_note(t, r, category).nil? }
        else
          source = category["min_weight_grams"].nil? ? records : all_records.select { |r| record_qualification_note(t, r, minimum: category["min_weight_grams"]).nil? }
          source.select { |r| SpeciesMatch.allowed?(species, r.species) }
        end
        pool = pool.reject(&:confirmed_window?) if %w[first last].include?(kind)
        pool = pool.select { |r| r.weight_grams.present? } if %w[biggest smallest total nearest].include?(kind)
        pool = pool.reject { |r| used.include?(r.seat) } if t.one_award_per_seat
        result = nil
        single = nil
        tie_time = ->(stamp) { category["tie_break"] == "latest" ? -stamp.to_f : stamp.to_f }
        case kind
        when "biggest"
          single = pool.min_by { |r| [-r.weight_grams, tie_time.call(time.call(r)), r.id] }
        when "smallest"
          single = pool.min_by { |r| [r.weight_grams, tie_time.call(time.call(r)), r.id] }
        when "first"
          single = pool.min_by { |r| [time.call(r), r.id] }
        when "last"
          single = pool.min_by { |r| [-time.call(r).to_f, r.id] }
        when "nearest"
          single = pool.min_by { |r| [(r.weight_grams - category["target_grams"]).abs, tie_time.call(time.call(r)), r.id] }
        when "most", "total"
          groups = pool.group_by(&:seat).map do |seat, rows|
            { seat: seat, fish_count: rows.length, weight_grams: rows.any? { |r| r.weight_grams.present? } ? rows.sum { |r| r.weight_grams || 0 } : nil, reached: rows.map(&time).max }
          end
          if kind == "total" && (category["min_weight_grams"] || t.min_weight_grams).zero?
            # A group residual can compete only if every unweighed member independently meets all non-weight conditions.
            # It never contributes an invented per-fish weight or doubles already recorded individual weights.
            by_id = all_records.index_by(&:id)
            t.bulk_weights.valid_records.each do |g|
              next if g.residual_grams.zero? || (t.one_award_per_seat && used.include?(g.seat))
              members = g.fish_ids.map { |id| by_id[id] }
              next if members.any?(&:nil?)
              missing = members.select { |r| r.weight_grams.nil? }
              next if missing.empty? || !missing.all? { |r| record_qualification_note(t, r, minimum: 0).nil? && SpeciesMatch.allowed?(species, r.species) }
              group = groups.find { |row| row[:seat] == g.seat }
              stamp = missing.map(&time).max
              if group
                group[:weight_grams] += g.residual_grams
                group[:fish_count] += missing.length
                group[:reached] = [group[:reached], stamp].max
              else
                groups << { seat: g.seat, fish_count: missing.length, weight_grams: g.residual_grams, reached: stamp }
              end
            end
          end
          result = groups.min_by { |r| [-(kind == "most" ? r[:fish_count] : r[:weight_grams]), tie_time.call(r[:reached]), r[:seat]] }
          result = result.except(:reached) if result
        end
        result = weighing_row(single) if single
        winners[kind] ||= single || result if result
        results[category["key"]] = result
        used << result[:seat] if result && t.one_award_per_seat
      end
      # When a most-fish category exists, its criteria govern the count ranking.
      counts = if categories.any? { |c| c["kind"] == "most" } || t.recording_mode != "weight"
        primary = categories.find { |c| c["kind"] == "most" }
        count_records = if primary
          all_records.select { |r| most_qualification_note(t, r, primary).nil? }
        else
          records
        end
        count_records.group_by(&:seat).map { |seat, rows| { seat: seat, fish_count: rows.length, reached: rows.map(&time).max } }
          .sort_by { |r| [-r[:fish_count], primary && primary["tie_break"] == "latest" ? -r[:reached].to_f : r[:reached].to_f, r[:seat]] }
          .each_with_index.map { |r, i| r.except(:reached).merge(rank: i + 1) }
      else
        []
      end
      { biggest: winners["biggest"], smallest: winners["smallest"], most: winners["most"], count_ranking: counts, results: results }
    end

    # Confirmation is separate from the fish journal. A manual decision never
    # fabricates a weigh-in or increments catch/gift totals.
    def auto_award_token(t, category, row)
      fields = row && row.slice(:id, :seat, :weight_grams, :fish_count, :species, :caught_at, :weighed_at)
      Digest::SHA256.hexdigest([category.except("prize"), t.qualifying_species, t.min_weight_grams,
        t.one_award_per_seat, t.recording_mode, t.starts_at.iso8601, catch_cutoff(t).iso8601, fields].to_json)
    end

    def auto_award_current?(t, category, candidate, snapshot)
      snapshot.present? && (t.status == "finished" || snapshot["token"] == auto_award_token(t, category, candidate))
    end

    def effective_auto_results(t, categories, auto)
      auto[:results].transform_keys(&:to_s).each_with_object({}) do |(key, candidate), result|
        category = categories.find { |c| c["key"] == key }
        snapshot = t.confirmed_auto_awards[key]
        result[key] = auto_award_current?(t, category, candidate, snapshot) ? snapshot["result"]&.symbolize_keys : candidate
      end
    end

    def auto_award_snapshot(t, category, candidate, result)
      { "token" => auto_award_token(t, category, candidate), "result" => result&.stringify_keys,
        "confirmed_at" => Time.current.iso8601, "confirmed_by_id" => current_user.id }
    end

    def confirm_auto_award!(t, categories, category)
      check!(%w[running settling finished].include?(t.status), "Chỉ xác nhận khi giải đã bắt đầu.")
      key = category["key"]
      auto = automatic_awards(t, categories)
      candidate = auto[:results][key]
      check!(params[:candidate_token] == auto_award_token(t, category, candidate), "Kết quả đã thay đổi. Tải lại để kiểm tra trước khi xác nhận.")
      if params[:operation] == "override"
        reason = correction_reason!
        seat = parse_number(params[:seat])
        check!(seat.between?(1, t.capacity), "Ô nhận giải không hợp lệ.")
        result = { seat: seat }
        if category["kind"] == "most"
          count = parse_number(params[:fish_count])
          check!(count.between?(1, 3000), "Nhập số cá từ 1 đến 3.000.")
          result[:fish_count] = count
        elsif %w[first last].include?(category["kind"])
          if params[:caught_at].present?
            caught = parse_datetime(params[:caught_at])
            check!(caught >= t.starts_at && caught <= catch_cutoff(t) && caught <= Time.current, "Giờ lên cá không hợp lệ.")
            result[:caught_at] = caught.iso8601
          end
        else
          weight = parse_kg(params[:weight_kg])
          check!(weight.positive?, "Nhập trọng lượng lớn hơn 0.")
          result[:weight_grams] = weight
        end
        result[:owner_adjusted] = true
      else
        check!(candidate.present?, "Chưa có ô đủ điều kiện. Chọn Sửa kết quả để xác nhận thủ công.")
        result = candidate.slice(:id, :seat, :weight_grams, :fish_count, :species, :caught_at, :weighed_at, :catch_time_confirmed)
      end
      if t.one_award_per_seat
        used = effective_auto_results(t, categories, auto).except(key).values.filter_map { |r| r && r[:seat] }
        used += t.manual_award_results.values.filter_map { |r| r["seat"] }
        check!(!used.include?(result[:seat]), "Ô đã nhận hạng mục khác. Kiểm tra quy tắc mỗi ô một giải.")
      end
      before = t.confirmed_auto_awards.deep_dup
      updated = before.merge(key => auto_award_snapshot(t, category, candidate, result))
      t.update!(confirmed_auto_awards: updated)
      log_change!(t, "Xác nhận / sửa kết quả hạng mục", before, updated, reason)
    end

    def finalize_auto_awards!(t)
      categories = AwardConfiguration.effective(t)
      auto = automatic_awards(t, categories)
      before = t.confirmed_auto_awards.deep_dup
      updated = before.dup
      categories.reject { |c| AwardConfiguration.manual?(c) }.each do |category|
        key = category["key"]
        candidate = auto[:results][key]
        snapshot = before[key]
        check!(!snapshot || auto_award_current?(t, category, candidate, snapshot), "Hạng mục #{category["title"]} đã thay đổi. Vui lòng xác nhận hoặc sửa lại kết quả.")
        if !snapshot
          result = candidate&.slice(:id, :seat, :weight_grams, :fish_count, :species, :caught_at, :weighed_at, :catch_time_confirmed)
          updated[key] = auto_award_snapshot(t, category, candidate, result)
        end
      end
      if t.one_award_per_seat
        seats = updated.values.filter_map { |row| row.dig("result", "seat") } + t.manual_award_results.values.filter_map { |r| r["seat"] }
        check!(seats.uniq.length == seats.length, "Có ô nhận nhiều giải. Vui lòng sửa kết quả trước khi công bố.")
      end
      t.update!(confirmed_auto_awards: updated)
      log_change!(t, "Chốt kết quả tự động", before, updated)
    end

    def datetime_local(value)
      value.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    end

    def datetime_display(value)
      value.in_time_zone("Asia/Ho_Chi_Minh").strftime("%d/%m/%Y · %H:%M")
    end

    def tournament_path(t)
      "/giai-dau/#{t.public_slug}"
    end

    def list_field_sql(field)
      raise ArgumentError unless %w[identity location schedule].include?(field)
      return "TRUE" if requested_manager_pond || (!manager_only? && site_admin?)
      return "(visibility_fields IS NULL OR visibility_fields ->> '#{field}' = 'true')" if manager_only?
      owner = can_create? ? Tournament.connection.quote(current_user.id) : "NULL"
      operator = active_member? ? " OR sorae_tournaments.id IN (SELECT tournament_id FROM sorae_tournament_operators WHERE user_id = #{Tournament.connection.quote(current_user.id)})" : ""
      "(visibility_fields IS NULL OR visibility_fields ->> '#{field}' = 'true' OR owner_id = #{owner}#{operator})"
    end

    def owner_info(user)
      return nil unless user
      avatar = user.respond_to?(:avatar_template) ? user.avatar_template.to_s.gsub("{size}", "48") : nil
      { username: user.username, avatar_url: avatar.presence,
        path: "/giai-dau?owner=#{ERB::Util.url_encode(user.username)}",
        profile_path: "/u/#{ERB::Util.url_encode(user.username)}" }
    end

    # Bounded card data; never return full detail, private grants, notes or sessions.
    # Use the same award algorithm as the detail board so preview winners agree.
    def list_preview(t, manage)
      flags = manage ? Visibility::FIELDS.index_with { true } : Visibility.flags(t)
      data = {}
      if flags["identity"]
        media = media_detail(t)
        data[:event_logo] = media[:event_logo]
        data[:pond_logo] = media[:pond_logo]
      end
      return data unless t.live?
      valid = t.weighings.valid_records
      data[:occupied_count] = t.seat_assignments.occupied.count if flags["booked"]
      data[:weigh_count] = valid.count if flags["fish_count"]
      data[:recording_mode] = t.recording_mode
      if flags["awards"] && t.competition?
        categories = AwardConfiguration.effective(t)
        auto = automatic_awards(t, categories)
        effective = effective_auto_results(t, categories, auto)
        data[:preview_awards] = categories.filter_map do |c|
          next unless %w[biggest smallest most total].include?(c["kind"])
          r = AwardConfiguration.manual?(c) ? t.manual_award_results[c["key"]]&.symbolize_keys : effective[c["key"]]
          next unless r
          # Strict allowlist; no images, names, times, notes or internal identifiers.
          { title: c["title"], kind: c["kind"], seat: r[:seat],
            weight_grams: (r[:weight_grams] unless c["kind"] == "most"),
            fish_count: (r[:fish_count] if c["kind"] == "most") }.compact
        end.first(3)
      end
      if flags["gifts"]
        program = t.gift_programs.order(:id).first
        if program
          data[:preview_gift] = { title: program.title, reward: program.reward }
          if flags["gift_stock"]
            allocated = program.grants.count
            data[:preview_gift].merge!(remaining: program.stock && [program.stock - allocated, 0].max,
              limited: !program.stock.nil?, delivered: program.grants.where.not(delivered_at: nil).count)
          end
        end
      end
      data
    end

    def summary(t, count = nil)
      count = t.live? ? t.manual_count : (count || t.approved.count)
      {
        id: t.id, title: t.title, pond_name: t.pond_name, address: t.address,
        public_path: tournament_path(t), can_delete: owner_manager?(t), can_manage: manager?(t),
        fishing_type: t.fishing_type, owner: t.owner&.username || "Tài khoản đã xóa", owner_info: owner_info(t.owner),
        starts_at: datetime_local(t.starts_at), ends_at: datetime_local(t.ends_at),
        starts_label: datetime_display(t.starts_at), ends_label: datetime_display(t.ends_at),
        fee_vnd: t.fee_vnd, fee_text: t.fee_text, capacity: t.capacity, approved_count: count,
        mode: t.mode, program_kind: t.program_kind, competition: t.competition?, pond_slug: t.pond&.slug, pond_path: t.pond && "/giai-dau?pond=#{t.pond.slug}", available_count: [t.capacity - count, 0].max,
        ends_at_iso: t.ends_at.iso8601, starts_at_iso: t.starts_at.iso8601,
        status: t.status, status_label: (t.live? && t.status == "open" ? "Đang nhận đặt ô" : (t.live? && t.status == "running" && Time.current >= t.ends_at ? "Đã hết giờ – Chờ tổng kết" : (t.live? && t.status == "running" && Time.current < t.starts_at ? "Sắp diễn ra" : STATUS_TEXT.fetch(t.status)))),
      }
    end

    def row(r, include_score: false)
      h = {
        id: r.id, username: r.user&.username || "Tài khoản đã xóa",
        status: r.status, status_label: REG_TEXT.fetch(r.status), seat: r.seat,
      }
      h.merge!(weight_grams: r.weight_grams, fish_count: r.fish_count) if include_score
      h
    end

    def ranked(t)
      regs = t.approved.includes(:user).order(weight_grams: :desc, fish_count: :desc, id: :asc)
      last = nil
      rank = 0
      regs.each_with_index.map do |r, i|
        score = [r.weight_grams, r.fish_count]
        rank = i + 1 if score != last
        last = score
        row(r, include_score: true).merge(rank: rank)
      end
    end

    def media_detail(t)
      images = t.media_items.where(kind: %w[event_logo pond_logo award_photo]).includes(:upload).order(:id).filter_map do |item|
        upload = item.upload
        next unless upload && !upload.secure?
        { id: item.id, kind: item.kind, caption: item.caption, url: Discourse.store.cdn_url(upload.url) }
      end
      pond_logo = images.find { |i| i[:kind] == "pond_logo" }
      legacy = t.pond&.logo_upload
      if !t.suppress_legacy_pond_logo && legacy && !legacy.secure?
        pond_logo = { id: "legacy-pond-logo", kind: "pond_logo", url: Discourse.store.cdn_url(legacy.url) }
      end
      { media: images, event_logo: images.find { |i| i[:kind] == "event_logo" },
        pond_logo: pond_logo, award_photos: images.select { |i| i[:kind] == "award_photo" } }
    end

    def detail(t)
      authorize_view!(t)
      manage = management_view?(t) && params[:tv] != "true" && params[:view] != "public"
      raise Discourse::NotFound unless manage || (Safe.allowed?(t) && t.safe_digest == Safe.digest(t))
      data = raw_detail(t, manage)
      data[:safe] = Safe.status(t, manage: manage)
      data[:safe_admin] = site_admin? if manage
      data[:safe_can_submit] = owner_manager?(t) if manage
      data[:registration_open] = false unless Safe.allowed?(t)
      add_manager_public_names!(data, t) if t.live?
      data[:can_delete] = false unless manage
      if manager_only?
        data[:registration_open] = false unless manage
        data.delete(:own_registration) unless manage
        data[:manager_path] = "/quan-ly-ho-cau/giai-dau?pond_id=#{t.pond_id}&id=#{t.id}" if !manage && params[:tv] != "true" &&
          t.pond_id && manager_access? && (site_admin? || t.owner_id == current_user.id)
      end
      data[:manager_managed] = t.manager_managed? if manage
      data[:manager_pond_id] = t.pond_id if manage && params[:manager_pond_id].present?
      if manage
        if t.pond_id && defined?(::SoraeManager::Profile) && defined?(::SoraeManager::FishType) && ::SoraeManager::FishType.column_names.include?("catalog_active")
          profile = ::SoraeManager::Profile.find_by(pond_id: t.pond_id)
          data[:manager_fish_species] = profile.fish_types.where(catalog_active: true).order(:name).pluck(:name) if profile
        end
        data[:can_manage_operators] = owner_manager?(t)
        data[:can_manage_privacy] = owner_manager?(t)
        data.merge(display: Visibility::FIELDS.index_with { true }, visibility_mode: t.visibility_mode,
          visibility_fields: Visibility.flags(t), share_path: Visibility.share_path(t))
      else
        Visibility.filter(data, t)
      end
    end

    # Public display names only. Resolve from the exact linked visit, never
    # from the current occupant of a historically reused seat. No contact,
    # financial data or linkage IDs are included in the public response.
    def add_manager_public_names!(data, t)
      links = manager_links(t)
      return unless links
      links = links.includes(:visit).to_a
      return if links.empty?
      by_visit = links.index_by(&:visit_id)
      by_seat = links.group_by(&:seat)
      fish = t.weighings.pluck(:id, :seat, :manager_visit_id)
      by_fish = fish.index_by(&:first)
      fish_by_seat = t.weighings.valid_records.pluck(:id, :seat, :manager_visit_id).group_by { |r| r[1] }
      name_for_ids = lambda do |ids|
        ids = ids.uniq
        ids.length == 1 && ids.first && by_visit[ids.first]&.visit&.guest_name.presence
      end
      name_for_row = lambda do |row|
        id = row[:id] || row["id"]
        seat = row[:seat] || row["seat"]
        record = by_fish[id.to_i] if id
        seat = seat.to_i if seat
        if record && record[1] == seat
          name_for_ids.call([record[2]])
        elsif id.nil?
          # Aggregate rankings are seat-based. Do not credit a single person
          # if a seat has catches from different/unknown visits.
          records = fish_by_seat[seat] || []
          name_for_ids.call(records.map(&:last)) if records.present?
        end
      end
      decorate = lambda do |row|
        name = name_for_row.call(row)
        row[:public_angler] = name if name.present?
      end
      Array(data[:seats]).each do |row|
        link = Array(by_seat[row[:number]]).find { |x| x.released_at.nil? }
        row[:public_angler] = link.visit.guest_name if link&.visit&.guest_name.present?
      end
      %i[history ranking count_ranking].each { |key| Array(data[key]).each(&decorate) }
      Array(data[:category_rankings]).each { |g| Array(g[:rows]).each(&decorate) }
      %i[biggest smallest most].each { |key| decorate.call(data[key]) if data[key] }
      Array(data[:awards]).each do |award|
        result = award["result"]
        next unless result
        # Duplicate: some manual result hashes are loaded directly from JSON.
        row = result.dup
        award["result"] = row
        if award["manual"] || row["owner_adjusted"] || row[:owner_adjusted]
          seat = row["seat"] || row[:seat]
          time = row["caught_at"] || row[:caught_at] || row["confirmed_at"] || row[:confirmed_at]
          moment = Time.iso8601(time.to_s) rescue nil
          candidates = Array(by_seat[seat.to_i]) if seat
          candidates ||= []
          candidates = candidates.select { |x| x.visit.started_at <= moment && (!x.released_at || moment <= x.released_at) } if moment && candidates.length>1
          name = name_for_ids.call(candidates.map(&:visit_id))
          row[:public_angler] = name if name.present?
        else
          decorate.call(row)
        end
      end
      grants = GiftGrant.where(gift_program_id: t.gift_programs.select(:id)).pluck(:id, :fish_ids).to_h
      Array(data[:gifts]).each do |g|
        Array(g[:grants]).each do |row|
          ids = Array(grants[row[:id]]).map { |id| by_fish[id.to_i]&.last }
          name = name_for_ids.call(ids)
          row[:public_angler] = name if name.present?
        end
      end
      data[:spontaneous_gifts] = Array(data[:spontaneous_gifts]).map do |gift|
        row = gift.dup
        stamp = Time.iso8601(gift["session_key"].to_s) rescue nil
        matches = Array(by_seat[gift["seat"].to_i]) if gift["seat"]
        matches ||= []
        matches = matches.select { |x| stamp && x.visit.started_at.to_i == stamp.to_i } if matches.length>1
        name = name_for_ids.call(matches.map(&:visit_id))
        row["public_angler"] = name if name.present?
        row
      end
    end

    def raw_detail(t, manage)
      return live_detail(t, manage) if t.live?
      own = current_user && t.registrations.find_by(user_id: current_user.id)
      data = summary(t).merge(
        rules: t.rules, rules_blocks: rules_detail(t), rules_html: (PrettyText.cook(t.rules) if t.rules_markdown && t.rules_blocks.blank?), change_logs: manage ? change_log_detail(t) : [], rules_markdown: t.rules_markdown, prizes: t.prizes, prizes_markdown: t.prizes_markdown, prizes_html: (PrettyText.cook(t.prizes) if t.prizes_markdown && t.prizes.present?), can_manage: manage, logged_in: current_user.present?,
        own_registration: own && row(own), registration_open: t.registration_open?,
        drawn: t.drawn_at.present?,
        can_edit: manage, can_edit_full: manage && t.status == "open" && !t.registrations.exists?,
        can_edit_schedule: manage && t.schedule_editable?,
        seat_warning_minutes: t.seat_warning_minutes,
        participants: t.drawn_at ? t.approved.includes(:user).order(:seat).map { |r| row(r) } : [],
        results: t.status == "finished" ? ranked(t) : [],
      )
      if manage
        data[:registrations] = t.registrations.includes(:user).order(:id).map { |r| row(r, include_score: true) }
      end
      data.merge(media_detail(t))
    end

    def weighing_row(r)
      photo = r.photo_upload
      {
        id: r.id, seat: r.seat, weight_grams: r.weight_grams, species: r.species, weighed_local: datetime_local(r.weighed_at),
        weighed_at: r.weighed_at.iso8601,
        caught_at: (r.caught_at || (r.weighed_at unless r.confirmed_window?))&.iso8601,
        caught_local: (datetime_local(r.caught_at || r.weighed_at) unless r.confirmed_window?),
        catch_time_confirmed: r.confirmed_window?,
        time_label: datetime_display(r.weighed_at),
        qualified: r.qualified, qualification_note: r.qualification_note, weigh_note: r.weigh_note,
        photo_url: photo && !photo.secure? ? Discourse.store.cdn_url(photo.url) : nil,
        voided: r.voided_at.present?, void_reason: r.void_reason,
      }
    end

    def live_detail(t, manage)
      valid = t.weighings.valid_records
      eligible = t.weighings.eligible
      # Only the best eligible fish per seat belongs on the overall ranking.
      categories = t.competition? ? AwardConfiguration.effective(t) : []
      kinds = categories.map { |c| c["kind"] }
      direction = kinds.include?("smallest") && !kinds.include?("biggest") ? :asc : :desc
      best = eligible.where.not(weight_grams: nil).select("DISTINCT ON (seat) sorae_tournament_weighings.*")
        .order(:seat, weight_grams: direction, weighed_at: :asc, id: :asc)
        .includes(:photo_upload).to_a
        .sort_by { |r| [direction == :asc ? r.weight_grams : -r.weight_grams, r.weighed_at, r.id] }
      category_rankings = []
      seat_weight_rankings = {}
      if t.competition? && t.recording_mode != "count"
        all_weighted = valid.where.not(weight_grams: nil).includes(:photo_upload).to_a
        %w[biggest smallest].each do |kind|
          c = categories.find { |category| category["kind"] == kind }
          pool = all_weighted.select do |r|
            eligible_for_category = c.nil? || c["min_weight_grams"].nil? ? r.qualified : record_qualification_note(t, r, minimum: c["min_weight_grams"]).nil?
            eligible_for_category && SpeciesMatch.allowed?(c&.dig("species"), r.species)
          end
          sorted = pool.sort_by { |r| [kind == "smallest" ? r.weight_grams : -r.weight_grams, (c&.dig("tie_break") == "latest" ? -1 : 1) * (r.caught_at || r.weighed_at).to_f, r.id] }
          rows = sorted.uniq(&:seat).each_with_index.map { |r,i| weighing_row(r).merge(rank: i + 1) }
          # Ranking is independent of exclusive award allocation and manual awards.
          seat_weight_rankings[kind] = rows.index_by { |r| r[:seat] }
          category_rankings << { kind: kind, rows: rows } if c
        end
      end
      automatic = automatic_awards(t, categories, eligible)
      effective = effective_auto_results(t, categories, automatic)
      biggest, smallest, most = %w[biggest smallest most].map do |kind|
        categories.select { |c| c["kind"] == kind }.filter_map { |c| effective[c["key"]] }.first
      end
      count_ranking = automatic[:count_ranking]
      count_by_seat = count_ranking.index_by { |r| r[:seat] }
      manual_results = t.manual_award_results || {}
      prize_images = t.media_items.where(kind: "prize_photo").includes(:upload).index_by(&:award_key)
      awards = categories.map do |category|
        result = if AwardConfiguration.manual?(category)
          value = manual_results[category["key"]]
          value && value.except("confirmed_by_id")
        else
          effective[category["key"]]
        end
        media = prize_images[category["key"]]
        prize_photo = media && media.upload && !media.upload.secure? ? { id: media.id, url: Discourse.store.cdn_url(media.upload.url) } : nil
        candidate = automatic[:results][category["key"]]
        snapshot = t.confirmed_auto_awards[category["key"]]
        confirmed = !AwardConfiguration.manual?(category) && auto_award_current?(t, category, candidate, snapshot)
        row = category.merge("manual" => AwardConfiguration.manual?(category), "result" => result, "prize_photo" => prize_photo,
          "confirmed" => confirmed, "needs_reconfirm" => snapshot.present? && !confirmed)
        row["candidate_token"] = auto_award_token(t, category, candidate) if manage && !AwardConfiguration.manual?(category)
        row["has_candidate"] = candidate.present? if manage && !AwardConfiguration.manual?(category)
        row
      end
      seat_counts = valid.group(:seat).count
      # Full per-species totals, independent of the paginated recent journal.
      seat_species = {}
      if manage || (Visibility.flags(t)["history"] && Visibility.flags(t)["fish_count"])
        valid.group(:seat, :species).pluck(:seat, :species, Arel.sql("COUNT(*)"), Arel.sql("SUM(weight_grams)"), Arel.sql("COUNT(weight_grams)")).each do |n, species, count, grams, weighed|
          (seat_species[n] ||= []) << { species: species, count: count, grams: t.recording_mode == "count" || weighed.zero? ? nil : grams, unweighed: t.recording_mode == "count" ? nil : count - weighed }
        end
      end
      best_by_seat = best.index_by(&:seat)
      occupied = t.seat_assignments.occupied.index_by(&:seat)
      supplements = t.seat_events.where(action: "supplement").index_by(&:seat)
      session_fish = manage ? valid.pluck(:seat, :caught_at, :weighed_at, :catch_confirmed_from, :catch_confirmed_until).group_by(&:first) : {}
      seat_weight_scope = manage || Visibility.flags(t)["history"] ? valid : eligible
      seat_max_weights = t.recording_mode != "count" ? seat_weight_scope.where.not(weight_grams: nil).group(:seat).maximum(:weight_grams) : {}
      seat_min_weights = t.recording_mode != "count" ? seat_weight_scope.where.not(weight_grams: nil).group(:seat).minimum(:weight_grams) : {}
      reserved = t.seat_assignments.where(reserved: true).index_by(&:seat)
      manager_seats = manage ? (manager_links(t)&.where(released_at: nil)&.pluck(:seat) || []) : []
      manager_reservations = if manage && defined?(::SoraeManager::Booking) && ::SoraeManager::Booking.column_names.include?("tournament_id")
        ::SoraeManager::Booking.where(tournament_id: t.id,status: "reserved").pluck(:seat)
      else
        []
      end
      # Show only the latest valid evidence image for a seat; the full journal retains each image.
      photo_by_seat = valid.where.not(photo_upload_id: nil)
        .select("DISTINCT ON (seat) sorae_tournament_weighings.*")
        .order(:seat, weighed_at: :desc, id: :desc).includes(:photo_upload).to_a.index_by(&:seat)
      top_ranks = kinds.include?("biggest") ? best.first(3).each_with_index.to_h { |r, i| [r.seat, i + 1] } : {}
      history = t.weighings
      history = history.valid_records unless manage
      if params[:seat].present?
        seat = parse_number(params[:seat])
        check!(seat.between?(1, t.capacity), "Ô câu không tồn tại.")
        history = history.where(seat: seat)
      end
      delivered_by_seat = {}
      if manage || (Visibility.flags(t)["gifts"] && Visibility.flags(t)["gift_history"] && Visibility.flags(t)["gift_stock"])
        delivered_by_seat = GiftGrant.where(gift_program_id: t.gift_programs.select(:id)).where.not(delivered_at: nil).group(:seat).count
        t.spontaneous_gifts.each do |g|
          next unless g["delivered"] && !g["cancelled"]
          delivered_by_seat[g["seat"]] = delivered_by_seat.fetch(g["seat"], 0) + 1
        end
      end
      last_entry = valid.order(id: :desc).first
      bulk_scope = t.bulk_weights.valid_records
      bulk_members = bulk_scope.pluck(:fish_ids).flatten
      bulk_only_count = bulk_members.empty? ? 0 : valid.where(id: bulk_members, weight_grams: nil).count
      bulk_history = params[:seat].present? ? bulk_scope.where(seat: seat) : bulk_scope
      primary_most = categories.find { |c| c["kind"] == "most" }

      summary(t).merge(
        rules: t.rules, rules_blocks: rules_detail(t), rules_html: (PrettyText.cook(t.rules) if t.rules_markdown && t.rules_blocks.blank?), change_logs: manage ? change_log_detail(t) : [], rules_markdown: t.rules_markdown, prizes: t.prizes, prizes_markdown: t.prizes_markdown, prizes_html: (PrettyText.cook(t.prizes) if t.prizes_markdown && t.prizes.present?), can_manage: manage, can_edit: manage,
        can_edit_full: manage && t.status == "open" && !t.weighings.exists? && !t.registrations.exists?,
        can_edit_scoring: manage && %w[open running settling].include?(t.status),
        can_edit_schedule: manage && t.schedule_editable?,
        seat_warning_minutes: t.seat_warning_minutes, catch_cutoff_iso: (catch_cutoff(t).iso8601 if manage),
        manual_count: t.manual_count, occupied_count: occupied.size, reserved_count: reserved.size, booked_count: occupied.size + reserved.size,
        vacant_count: t.capacity - occupied.size - reserved.size,
        recording_mode: t.recording_mode,
        award_mode: t.award_mode,
        award_biggest: t.award_biggest, award_smallest: t.award_smallest,
        award_categories: categories, awards: awards, gifts: gift_detail(t, manage), recurrence_days: manage ? t.recurrence_days : [], recurrence_auto: manage && t.recurrence_auto,
        operations: operation_statistics(t, manage),
        total_grams: (combined_total_grams(t) if t.recording_mode == "weight" || valid.where.not(weight_grams: nil).exists? || bulk_scope.exists?),
        bulk_weights: bulk_history.order(id: :desc).limit(50).map { |g| bulk_weight_row(g, manage) },
        weighed_count: valid.where.not(weight_grams: nil).count, bulk_only_count: bulk_only_count,
        spontaneous_gifts: manage ? t.spontaneous_gifts : t.spontaneous_gifts.reject { |g| g["cancelled"] }.map(&:dup),

        show_biggest: kinds.include?("biggest"), show_smallest: kinds.include?("smallest"),
        show_most: kinds.include?("most") || t.recording_mode != "weight", ranking_smallest: direction == :asc,
        most: most, count_ranking: count_ranking,
        qualifying_species: t.qualifying_species, min_weight_kg: (t.min_weight_grams / 1000.0).to_s,
        one_award_per_seat: t.one_award_per_seat, photo_required: t.photo_required,
        actual_started_at: t.actual_started_at && datetime_display(t.actual_started_at),
        stopped_at: t.stopped_at && datetime_display(t.stopped_at),
        finished_at: t.published_at && datetime_display(t.published_at),
        server_now: Time.current.iso8601, weigh_count: seat_counts.values.sum, fish_count: seat_counts.values.sum,
        eligible_count: eligible.count, caught_seat_count: seat_counts.size,
        latest_id: last_entry&.id, latest_seat: last_entry&.seat,
        biggest: biggest,
        smallest: smallest,
        category_rankings: category_rankings,
        ranking: t.competition? ? best.each_with_index.map { |r, i| weighing_row(r).merge(rank: i + 1) } : [],
        seats: (1..t.capacity).map do |n|
          person = occupied[n]
          photo = photo_by_seat[n]&.photo_upload
          {
            number: n, fish_summary: seat_species.fetch(n, []), manager_linked: manage && (manager_seats.include?(n) || manager_reservations.include?(n)), count: seat_counts.fetch(n, 0), delivered_gifts: delivered_by_seat.fetch(n, 0),
            session_fish_count: manage && person&.session_starts_at ? Array(session_fish[n]).count { |_, caught, weighed, from, until_at| (from || caught || weighed) >= person.session_starts_at && (!person.session_ends_at || (until_at || caught || weighed) <= person.session_ends_at) } : nil,
            occupied: person.present?, angler_label: person ? person.angler_label : supplements[n]&.angler_label, reserved: reserved.key?(n),
            supplemented: supplements.key?(n),
            reservation_name: manage ? reserved[n]&.reservation_name : nil,
            reservation_at: manage && reserved[n]&.reservation_at ? datetime_local(reserved[n].reservation_at) : nil,
            reservation_note: manage ? reserved[n]&.reservation_note : nil,
            session_starts_at: (manage || Visibility.flags(t)["sessions"]) && person&.session_starts_at ? datetime_local(person.session_starts_at) : nil,
            session_ends_at: (manage || Visibility.flags(t)["sessions"]) && person&.session_ends_at ? datetime_local(person.session_ends_at) : nil,
            session_ends_iso: (manage || Visibility.flags(t)["sessions"]) && person&.session_ends_at ? person.session_ends_at.iso8601 : nil,
            session_starts_iso: (manage || Visibility.flags(t)["sessions"]) && person&.session_starts_at ? person.session_starts_at.iso8601 : nil,
            weight_grams: best_by_seat[n]&.weight_grams,
            seat_max_weight_grams: seat_max_weights[n], seat_min_weight_grams: seat_min_weights[n],
            top_rank: top_ranks[n],
            biggest_rank: seat_weight_rankings.dig("biggest", n, :rank),
            biggest_rank_grams: seat_weight_rankings.dig("biggest", n, :weight_grams),
            smallest_rank: seat_weight_rankings.dig("smallest", n, :rank),
            smallest_rank_grams: seat_weight_rankings.dig("smallest", n, :weight_grams),
            eligible_fish_count: count_by_seat[n]&.dig(:fish_count) || 0, count_rank: count_by_seat[n]&.dig(:rank),
            most_winner: most&.dig(:seat) == n,
            manual_awards: awards.filter_map { |award| award["title"] if award["manual"] && award["result"]&.dig("seat") == n },
            auto_awards: awards.filter_map { |award| award["title"] if !award["manual"] && award["result"]&.dig(:seat) == n },
            min_weight_grams: smallest&.dig(:seat) == n ? smallest[:weight_grams] : nil,
            photo_url: photo && !photo.secure? ? Discourse.store.cdn_url(photo.url) : nil,
          }
        end,
        history: history.includes(:photo_upload).order(weighed_at: :desc, id: :desc).limit(50).map do |r|
          row = weighing_row(r)
          row[:in_bulk_weight] = bulk_members.include?(r.id) if manage
          if primary_most && !r.voided_at
            note = most_qualification_note(t, r, primary_most)
            row[:count_eligible] = note.nil?
            row[:count_reason] = note
          end
          if manage && r.confirmed_window?
            row[:catch_window_label] = "#{datetime_display(r.catch_confirmed_from)} – #{datetime_display(r.catch_confirmed_until)}"
          end
          row
        end,
        seat_events: manage ? (params[:seat].present? ? t.seat_events.where("seat = ? OR target_seat = ?", seat, seat) : t.seat_events).order(created_at: :desc, id: :desc).limit(20).includes(:actor).map { |e|
          { actor: e.actor&.username, action: e.action, seat: e.seat, target_seat: e.target_seat, angler_label: e.angler_label, time_label: datetime_display(e.created_at),
            session_start_label: e.session_starts_at && datetime_display(e.session_starts_at),
            session_end_label: e.session_ends_at && datetime_display(e.session_ends_at) }
        } : [],
      ).merge(media_detail(t))
    end

    def success
      render json: { success: true }
    end

    def validation_error(e)
      render json: { errors: e.record.errors.full_messages }, status: :unprocessable_entity
    end

    def invalid_value(_e)
      render json: { errors: ["Dữ liệu không hợp lệ."] }, status: :unprocessable_entity
    end
  end
end
