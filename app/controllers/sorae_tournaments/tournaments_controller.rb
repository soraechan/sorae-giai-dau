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
    include AwardScoring
    private(*AwardScoring.instance_methods(false))
    requires_plugin PLUGIN_NAME
    requires_login except: [:index, :show, :slug_show, :pond_tournament]
    before_action :privacy_headers
    before_action :load_tournament, except: [:index, :create, :slug_show, :restore, :editor_image]
    before_action :require_manager, only: [:destroy, :update, :update_info, :add_media, :update_media_caption, :remove_media, :manual_registration, :manual_withdraw, :decision, :result, :transition, :draw, :live_count, :weigh, :void_weighing, :correct_weighing, :requalify, :bulk_weight_candidates, :bulk_weight, :void_bulk_weight, :most_criteria, :competition_setup, :manage_entries, :review_weighing, :award_delivery, :seat_status, :manual_award, :copy, :gift_program, :gift_deliver, :report, :recurrence, :privacy, :spontaneous_gift]
    before_action :require_owner, only: [:destroy, :privacy, :copy, :recurrence, :operators, :operator_search, :grant_operator, :revoke_operator]
    before_action :require_registered_mode, only: [:register, :withdraw, :manual_registration, :manual_withdraw, :decision, :result, :draw]
    before_action :require_live_mode, only: [:live_count, :weigh, :void_weighing, :correct_weighing, :requalify, :bulk_weight_candidates, :bulk_weight, :void_bulk_weight, :most_criteria, :competition_setup, :manage_entries, :review_weighing, :award_delivery, :seat_status, :manual_award, :gift_program, :gift_deliver, :report, :recurrence, :spontaneous_gift]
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
    rescue_from RuleViolation do |e|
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
        public_scope = scope.where(visibility_mode: "public")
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
          row.merge(deleted_label: datetime_display(t.deleted_at), purge_label: datetime_display(t.purge_after), trash_days_left: [(t.purge_after.to_i - Time.current.to_i).fdiv(86400).ceil, 0].max)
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
        logged_in: current_user.present?,
        page: page,
        has_more: items.length > 20,
      }
    end

    def show
      render json: detail(@tournament)
    end

    def create
      raise Discourse::InvalidAccess unless can_create?
      t = nil
      Tournament.transaction do
        attrs = tournament_params
        pond = requested_manager_pond
        raise Discourse::InvalidAccess if manager_only? && !pond
        owner_id = pond&.owner_id || current_user.id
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
          created.gift_programs.create!(gift.attributes.except("id","tournament_id","created_at","updated_at","stopped_at","pause_windows","permanently_stopped","rule_history","effective_from").merge(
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
        check!(!manager_links(@tournament)&.where(released_at: nil)&.exists?, "Trả các ô liên kết Manager trước khi xóa giải.")
        if defined?(::SoraeManager::Booking) && ::SoraeManager::Booking.column_names.include?("tournament_id")
          check!(!::SoraeManager::Booking.exists?(tournament_id: @tournament.id,status: "reserved"),"Hủy đặt ô trong Manager trước khi xóa giải.")
        end
        check!(params[:confirm] == "true", "Hãy xác nhận xóa giải đấu.")
        check!(owner_manager?(@tournament), "Chỉ chủ hồ hoặc quản trị viên được xóa giải.")
        @tournament.update!(deleted_at: Time.current, purge_after: 15.days.from_now, deleted_by_id: current_user.id)
        log_change!(@tournament, "Xóa giải vào thùng rác", {}, { deleted_at: @tournament.deleted_at.iso8601 })
      end
      success
    end

    def restore
      t = Tournament.trashed.find_by(id: params[:id])
      raise Discourse::NotFound unless t
      raise Discourse::InvalidAccess unless owner_manager?(t)
      if (pond = requested_manager_pond)
        raise Discourse::NotFound unless t.pond_id == pond.id && t.owner_id == pond.owner_id
      end
      t.with_lock do
        raise Discourse::InvalidAccess unless owner_manager?(t)
        raise Discourse::NotFound if t.deleted_at.nil?
        check!(!t.pond&.manager_archived?, "Hồ đã lưu trữ. Khôi phục hồ trước.")
        deleted = t.deleted_at.iso8601
        check!(t.purge_after.nil? || t.purge_after > Time.current, "Giải đã hết thời hạn khôi phục.")
        t.update!(deleted_at: nil, purge_after: nil, deleted_by_id: nil)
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
            check!(proposed.none? { |row| !AwardConfiguration.manual?(row) && (%w[biggest smallest nearest].include?(row["kind"]) || ((row["min_weight_grams"] || 0).positive? || row["max_weight_grams"] || row["strict_min"])) }, "Chế độ số lượng không hỗ trợ hạng mục tự động yêu cầu cân.")
          end
          attrs.merge!(award_config_attrs(proposed))
        end
        if @tournament.live? && @tournament.competition? && attrs.fetch(:recording_mode, @tournament.recording_mode) == "count"
          config = attrs[:award_categories] || AwardConfiguration.effective(@tournament)
          check!(config.none? { |row| !AwardConfiguration.manual?(row) && (%w[biggest smallest total nearest].include?(row["kind"]) || ((row["min_weight_grams"] || 0).positive? || row["max_weight_grams"] || row["strict_min"])) }, "Chọn chế độ kết hợp nếu có giải yêu cầu cân.")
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
        request_key = params[:request_key].to_s.presence if kind == "award_photo"
        if request_key
          check!(request_key.match?(/\A[a-zA-Z0-9-]{16,64}\z/), "Mã tải ảnh không hợp lệ.")
          next if @tournament.media_items.where(kind: kind, request_key: request_key).exists?
        end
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
        @tournament.media_items.create!(kind: kind, award_key: award_key, upload: upload, caption: caption, created_by_id: current_user.id, request_key: request_key)
        @tournament.update!(suppress_legacy_pond_logo: true) if kind == "pond_logo"
      end
      success
    end

    def update_media_caption
      with_visible_tournament_lock do
        item = @tournament.media_items.where(kind: "award_photo").find_by(id: params[:media_id])
        raise Discourse::NotFound unless item
        check!(params.key?(:caption), "Thiếu chú thích.")
        caption = params[:caption].to_s.strip.presence
        check!(caption.nil? || caption.length <= 200, "Chú thích tối đa 200 ký tự.")
        item.update!(caption: caption)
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
        check!(count <= @tournament.capacity - Array(@tournament.excluded_seats).size, "Số ô đã đặt không được vượt quá tổng số ô.")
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
        check!(!@tournament.excluded_seat?(seat) || %w[check_out unreserve].include?(action), "Ô không tham gia giải.")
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
          check!(!row.occupied? && !@tournament.entries.where(received_at: nil).exists?(seat: seat), "Ô đang có người hoặc đã bốc cho suất đăng ký.")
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
          check!(!@tournament.entries.where(received_at: nil).exists?(seat: target), "Ô đã bốc cho suất đăng ký.")
          check!(!@tournament.excluded_seat?(target), "Ô đích không tham gia giải.")
          check!(target.between?(1, @tournament.capacity) && target != seat, "Ô đích không hợp lệ.")
          check!(!@tournament.seat_assignments.booked.exists?(seat: target), "Ô đích đã có người hoặc được đặt.")
          destination = @tournament.seat_assignments.find_or_initialize_by(seat: target)
          destination.update!(row.attributes.slice("occupied", "reserved", "angler_label", "checked_in_at", "session_starts_at", "session_ends_at", "reservation_name", "reservation_at", "reservation_note").merge("updated_by_id" => actor, "checked_out_at" => nil))
          row.update!(occupied: false, reserved: false, angler_label: nil, reservation_name: nil, reservation_at: nil, reservation_note: nil, session_starts_at: nil, session_ends_at: nil, checked_out_at: now, updated_by_id: actor)
        when "check_in"
          check!(!row.occupied?, "Ô này đang có người ngồi.")
          Participation.new(@tournament).preserve_before_reuse!(seat) if @tournament.competition? && @tournament.seat_events.exists?(seat: seat)
          entry = @tournament.entries.find_by(seat: seat, received_at: nil)
          label = params[:angler_label].to_s.strip.presence || entry&.name
          Entry.mark_received!(@tournament, seat, label) if entry
          # The registration keeps the full name; legacy seat/event labels are limited to 50.
          label = label.slice(0, 50) if entry
          check!(label.nil? || label.length <= 50, "Tên hiển thị tối đa 50 ký tự.")
          # Keep API compatibility with previous versions; old entries without an end time need manual completion.
          session_start = params[:session_starts_at].present? ? parse_datetime(params[:session_starts_at]) : now
          session_end = params[:session_ends_at].present? ? parse_datetime(params[:session_ends_at]) : nil
          validate_session!(session_start, session_end) if session_end
          validate_check_in_window!(@tournament, session_start)
          if row.checked_out_at && session_start < row.checked_out_at && session_start.to_i / 60 == row.checked_out_at.to_i / 60
            session_start = row.checked_out_at
            validate_session!(session_start, session_end) if session_end
          end
          check!(!row.checked_out_at || session_start >= row.checked_out_at, "Giờ nhận mới không được trùng lượt đã trả ô.")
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
          check!(!@tournament.excluded_seat?(target) && !@tournament.entries.where(received_at: nil).exists?(seat: target), "Ô đích không thi đấu hoặc đã bốc cho suất đăng ký.")
          check!(target.between?(1, @tournament.capacity), "Ô đích không hợp lệ.")
          check!(target == seat || !@tournament.seat_assignments.booked.exists?(seat: target), "Ô đích đang có người ngồi.")
          session_start = parse_datetime(params[:session_starts_at])
          session_end = parse_datetime(params[:session_ends_at])
          validate_session!(session_start, session_end)
          check!(session_start >= old_end, "Ca mới không được bắt đầu trước khi ca cũ kết thúc.")
          check!(session_end > now, "Ca mới phải có giờ kết thúc sau hiện tại.")
          Participation.new(@tournament).preserve_before_reuse!(target) if @tournament.competition?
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
        check!(!@tournament.excluded_seat?(seat), "Ô không tham gia giải.")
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
        end
        # The actual server state decides whether an attestation is needed, even
        # if a report dialog was opened before the cutoff.
        late_phase = late_supplement_allowed?(@tournament) || weighed_at > cutoff
        outside = late_phase && !confirmed
        confirmed_from = confirmed_until = nil
        if outside
          # No invented catch time. Keep the actual entry time and explicitly
          # exclude this report from awards and gifts.
          caught_at = nil
          weighed_at = Time.current
        elsif params[:caught_at].present?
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
        check!(outside || weighed_at <= cutoff || confirmed, "Xác nhận cá đã lên trong thời gian thi đấu trước khi cân muộn.")
        note = qualification_note(@tournament, species, grams, caught_at)
        review_status = params[:review_status].presence || "automatic"
        check!(%w[automatic valid pending invalid].include?(review_status) && (@tournament.competition? || review_status == "automatic"), "Trạng thái xét cá không hợp lệ.")
        review_reason = AwardConfiguration.field(params[:review_reason], 200)
        check!(review_status == "automatic" || review_reason.length >= 3, "Nhập lý do xác nhận cá.")
        note = "Chờ xác nhận hợp lệ" if review_status == "pending"
        note = "Cá không hợp lệ" if review_status == "invalid"
        if outside
          review_status = "invalid"
          review_reason = "Không xác nhận cá lên hợp lệ trong giờ thi đấu"
          note = review_reason
        end
        photo = receive_photo(params[:photo_data])
        check!(!@tournament.photo_required || photo.present?, "Giải này yêu cầu ảnh xác nhận khi cân cá.")
        # A late attestation with no exact catch time may identify a unique
        # linked participation. Narrow its window to that participation rather
        # than inventing a timestamp or assigning to a different angler.
        if confirmed_from && confirmed_until
          candidates = manager_links(@tournament)&.where(seat: seat)&.includes(:visit)&.select do |link|
            link.visit.started_at <= confirmed_until && (!link.released_at || link.released_at >= confirmed_from)
          end
          if candidates&.one?
            link = candidates.first
            confirmed_from = [confirmed_from, link.visit.started_at].max
            confirmed_until = [confirmed_until, link.released_at].compact.min
          end
        end
        visit_id = manager_catch_visit(@tournament, seat, outside ? weighed_at : caught_at, confirmed_from, confirmed_until)
        if @tournament.manager_managed? || visit_id || manager_booking?(@tournament, seat)
          check!(params[:quick_receive] != "true", "Nhận hoặc liên kết ô trong Manager trước khi báo cá.")
          # A late historical report may exist without a financial visit. Explicitly
          # marked supplementation is permitted, and reported as unlinked for reconciliation.
          historical = late_supplement_allowed?(@tournament) && !manager_seat_linked?(@tournament, seat) &&
            !manager_booking?(@tournament, seat) && (params[:quick_supplement] == "true" ||
              @tournament.seat_events.exists?(seat: seat, action: "supplement") ||
              (outside && manager_links(@tournament)&.where(seat: seat)&.exists?))
          check!(visit_id.present? || historical, "Chưa xác định lượt câu trong Manager. Nhận/ liên kết ô hoặc bổ sung lịch sử khi tổng kết.")
          check!(params[:quick_supplement] != "true" || historical, "Ô đã có lượt Manager. Báo cá theo lượt.")
        end
        if @tournament.entries.where(received_at: nil).exists?(seat: seat)
          check!(params[:quick_receive] == "true", "Ô đã bốc thăm nhưng chưa nhận. Hãy nhận ô trước khi báo cá.")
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
            review_status: review_status, review_reason: (review_reason if review_status != "automatic"),
            reviewed_by_id: (current_user.id if review_status != "automatic"), reviewed_at: (Time.current if review_status != "automatic"),
            verified_by_id: current_user.id, request_key: index.zero? ? key : nil, manager_visit_id: visit_id,
          )
        end
        reconcile_manual_awards!(@tournament)
        GiftAllocation.refresh!(@tournament)
        log_change!(@tournament, "Báo cá / cân cá", {}, { seat: seat, fish_count: quantity, species: species, weight_grams: grams, caught_at: caught_at&.iso8601, weighed_at: weighed_at.iso8601, photo_upload_id: photo&.id, review_status: review_status, review_reason: (review_reason if review_status != "automatic"), catch_confirmed_from: confirmed_from&.iso8601, catch_confirmed_until: confirmed_until&.iso8601, request_key: key, operation_at: Time.current.iso8601(6) })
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
        check!(fish.map { |r| participation(t).key_for(r) }.uniq.one?, "Cân tổng chỉ gồm cá của cùng một lượt câu.")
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

    def competition_setup
      with_visible_tournament_lock do
        t = @tournament
        check!(t.live? && t.competition? && t.status == "open", "Chỉ khóa ô trước giờ thi đấu.")
        raw = params[:excluded_seats].to_s
        check!(raw.length <= 3000, "Danh sách ô quá dài.")
        parts = raw.split(/[\s,;]+/).reject(&:blank?)
        seats = parts.flat_map do |part|
          check!(/\A[0-9]{1,3}(?:-[0-9]{1,3})?\z/.match?(part), "Nhập số ô hoặc khoảng, ví dụ 1, 5-10.")
          first, last = part.split("-").map(&:to_i)
          last ||= first
          check!(first.between?(1, t.capacity) && last.between?(first, t.capacity), "Khoảng ô không hợp lệ.")
          (first..last).to_a
        end.uniq.sort
        check!(seats.all? { |n| n.between?(1, t.capacity) } && seats.size < t.capacity, "Số ô không hợp lệ.")
        check!(!t.seat_assignments.booked.where(seat: seats).exists? && !t.seat_events.where(seat: seats).exists? && !t.weighings.where(seat: seats).exists? && !t.entries.where(seat: seats).exists?, "Không khóa ô đã có dữ liệu hoặc đã bốc.")
        check!(t.entries.count <= t.capacity - seats.size && t.manual_count <= t.capacity - seats.size, "Số suất/ô đặt vượt số ô còn lại.")
        before = t.excluded_seats
        t.update!(excluded_seats: seats)
        log_change!(t, "Điều chỉnh ô không thi đấu", { excluded_seats: before }, { excluded_seats: seats })
      end
      success
    end

    # Keep immutable record IDs, even when the displayed registration order changes.
    def entry_order_editable?(t)
      t.status == "open" && t.entry_order_locked_at.nil?
    end

    def registration_labels_editable?(t)
      entry_order_editable?(t) && !t.entries.where.not(seat: nil).exists? && !t.entries.where.not(received_at: nil).exists?
    end

    def renumber_entries!(t, ordered)
      offset = [t.entry_sequence, t.entries.maximum(:entry_number).to_i, ordered.length].max + ordered.length + 1
      t.entries.update_all("entry_number = entry_number + #{offset}")
      ordered.each_with_index { |e, i| e.update_columns(entry_number: i + 1) }
      t.update!(entry_sequence: ordered.length)
    end

    def refresh_registration_labels!(t, new_ids = [])
      rows = t.entries.order(:entry_number).to_a
      groups = rows.group_by { |e| [(e.registrant_name || e.group_name || e.name).strip.unicode_normalize(:nfc).downcase, e.phone.to_s.gsub(/[\s.-]/, "")] }
      relabel = registration_labels_editable?(t)
      groups.each_value do |group|
        if relabel
          # Keep assigned suffixes independent from STT; only allocate missing suffixes.
          group = group.sort_by(&:id)
        end
        mutable = group.select { |e| e.registrant_name.present? && (relabel || new_ids.include?(e.id)) && e.received_at.nil? }
        used = group.filter_map { |e| e.name[/ - Suất (\d+)\z/, 1]&.to_i }
        mutable.each do |e|
          next if group.size > 1 && e.name.match?(/ - Suất \d+\z/) && !new_ids.include?(e.id)
          if group.size > 1
            n = 1
            n += 1 while used.include?(n)
            used << n
            suffix = " - Suất #{n}"
          else
            suffix = ""
          end
          e.update!(name: e.registrant_name.slice(0, 120 - suffix.length) + suffix)
        end
      end
    end

    def manage_entries
      with_visible_tournament_lock do
        t = @tournament
        check!(t.live? && t.competition? && %w[open running].include?(t.status), "Chỉ quản lý danh sách trước hoặc trong giờ thi.")
        operation = params[:operation]
        if operation == "public_list"
          check!(owner_manager?(t), "Chỉ chủ hồ được công khai danh sách.")
          before = t.public_entry_list
          t.update!(public_entry_list: params[:enabled] == "true")
          log_change!(t, "Cài đặt công khai danh sách thi đấu", { enabled: before }, { enabled: t.public_entry_list })
        elsif operation == "lock_order"
          check!(t.status == "open", "Chỉ chốt STT trước khi thi đấu.")
          if params[:enabled] == "false"
            t.update!(entry_order_locked_at: nil)
          else
            t.update!(entry_order_locked_at: Time.current)
          end
          log_change!(t, "Chốt / mở STT", {}, { locked: t.entry_order_locked_at.present? })
        elsif operation == "reorder"
          check!(entry_order_editable?(t), "STT đã chốt hoặc giải đã bắt đầu.")
          ids = params[:entry_ids].to_s.split(",").map { |n| parse_number(n) }
          current = t.entries.order(:entry_number).to_a
          check!(ids.uniq == ids && ids.sort == current.map(&:id).sort, "Danh sách vừa thay đổi. Tải lại trước khi sắp xếp.")
          before = current.map(&:id)
          if params[:previous_entry_ids].present?
            check!(params[:previous_entry_ids].to_s.split(",").map { |n| parse_number(n) } == before, "STT vừa thay đổi. Tải lại trước khi sắp xếp.")
          end
          renumber_entries!(t, ids.map { |id| current.find { |row| row.id == id } })
          log_change!(t, "Sắp xếp STT", { entry_ids: before }, { entry_ids: ids })
        elsif operation == "close_attendance"
          t.update!(attendance_closed_at: Time.current)
          log_change!(t, "Chốt kiểm phiếu", {}, { arrived: t.entries.where(attendance: "arrived").count })
        elsif operation == "receive_batch"
          check!(!t.manager_managed? && Time.current < t.ends_at, "Chỉ nhận ô trước khi hết giờ; giải dùng Manager phải nhận qua Manager.")
          numbers = params[:entry_numbers].to_s.split(",").map { |n| parse_number(n) }.uniq
          check!(numbers.size.between?(1, 25), "Mỗi lượt nhận tối đa 25 suất.")
          entries = t.entries.where(entry_number: numbers, received_at: nil).where.not(seat: nil).to_a
          check!(entries.size == numbers.size, "Danh sách vừa thay đổi. Tải lại rồi kiểm tra.")
          begin
            settings = params[:receive_settings].present? ? JSON.parse(params[:receive_settings].to_s) : nil
          rescue JSON::ParserError
            raise RuleViolation, "Thiết lập ca không hợp lệ."
          end
          check!(settings.nil? || (settings.is_a?(Array) && settings.size == entries.size && settings.all? { |r| r.is_a?(Hash) } && settings.all? { |r| r["id"].is_a?(Integer) } && settings.map { |r| r["id"] }.sort == entries.map(&:id).sort), "Thiết lập ca không hợp lệ.")
          entries.each do |e|
            setting = settings&.find { |r| r["id"] == e.id }
            start_at = setting ? parse_datetime(setting["started_at"]) : Time.current
            end_at = setting ? parse_datetime(setting["ends_at"]) : parse_datetime(params[:ends_at])
            name = setting ? setting["name"].to_s.strip.presence || e.name : e.name
            check!(name.length <= 120, "Tên người câu tối đa 120 ký tự.")
            check!(!t.excluded_seat?(e.seat) && !t.seat_assignments.booked.exists?(seat: e.seat), "Ô đã được nhận hoặc khóa.")
            quick_check_in!(t, e.seat, reserved: false, start_at: start_at, end_at: end_at, name: name)
          end
          log_change!(t, "Nhận ô hàng loạt", {}, { entry_numbers: numbers })
        elsif operation == "attendance_group"
          key = params[:group_key].to_s
          check!(key.present?, "Không tìm thấy nhóm.")
          entries = t.entries.where(group_key: key, received_at: nil).to_a
          check!(entries.any?, "Không còn suất chưa nhận ô.")
          entries.each { |e| e.update!(attendance: "arrived", checked_in_at: Time.current) }
          log_change!(t, "Kiểm phiếu nhóm", {}, { entry_ids: entries.map(&:id) })
        elsif operation == "add" || operation == "import"
          if operation == "add"
            raw = [params[:name], params[:phone], "1", "0", "unpaid", params[:quantity]].map(&:to_s).join("|")
            check!(!params[:name].to_s.match?(/[|\r\n]/) && !params[:phone].to_s.match?(/[|\r\n]/), "Tên/SĐT không chứa dấu | hoặc xuống dòng.")
          else
            raw = params[:entries_text].to_s
          end
          check!(raw.bytesize <= 100_000, "Danh sách quá dài.")
          lines = raw.lines.map(&:strip).reject(&:blank?)
          check!(lines.any? && lines.size + t.entries.count <= t.capacity - Array(t.excluded_seats).size, "Số suất vượt số ô thi đấu còn lại.")
          ids = lines.flat_map do |line|
            name, phone, sessions, deposit, payment, quantity = line.split("|", -1).map(&:strip)
            name = name.sub(/\A\d+[.)]\s*/, "").sub(/(?:✅\s*)+\z/, "").strip
            if phone.blank? && (match = name.match(/(?:0[0-9xX. _-]{8,14})(?=\s*\z)/))
              phone = match[0].strip
              name = name[0...match.begin(0)].sub(/[ _-]+\z/, "").strip
            end
            count = sessions.present? ? parse_number(sessions) : 1
            amount = deposit.present? ? parse_number(deposit) : 0
            qty = quantity.present? ? parse_number(quantity) : 1
            check!(name.present?, "Nhập tên cần thủ hoặc người đăng ký.")
            check!(qty.between?(1, t.capacity) && t.entries.count + qty <= t.capacity - Array(t.excluded_seats).size, "Số suất vượt số ô thi đấu còn lại.")
            check!(qty == 1 || (amount.zero? && [nil, "", "unpaid"].include?(payment)), "Nhóm nhiều người: nhập tiền cọc từng suất để tránh ghi trùng.")
            group = qty > 1 ? SecureRandom.uuid : nil
            Array.new(qty) do |i|
              t.entry_sequence += 1
              label = name
              t.entries.create!(entry_number: t.entry_sequence, group_key: group, group_name: (name if group), name: label, registrant_name: name, phone: phone.presence, sessions: count, deposit: amount, payment_status: payment.presence || (amount.positive? ? "deposit" : "unpaid")).id
            end
          end
          t.save!
          refresh_registration_labels!(t, ids)
          log_change!(t, "Nhập danh sách suất đăng ký", {}, { entry_ids: ids, count: ids.size })
        else
          entry = params[:entry_id].present? ? t.entries.find(params[:entry_id]) : t.entries.find_by!(entry_number: parse_number(params[:entry_number]))
          if operation == "assign" && params[:entry_number].present?
            check!(entry.entry_number == parse_number(params[:entry_number]), "STT vừa thay đổi. Tải lại trước khi xếp ô.")
          end
          check!(entry.received_at.nil?, "Suất đã nhận ô, xem lịch sử lượt câu.")
          before = entry.attributes.slice("attendance", "seat", "payment_status", "deposit", "sessions", "fee_due", "recorded_paid")
          case operation
          when "edit"
            entry.update!(name: params[:name].to_s.strip, registrant_name: params[:name].to_s.strip, phone: params[:phone].to_s.strip.presence)
            refresh_registration_labels!(t, [entry.id])
          when "delete"
            reason = correction_reason!
            check!(entry.deposit.zero? && entry.recorded_paid.to_i.zero? && entry.payment_status == "unpaid", "Suất đã ghi tiền; đối soát và chỉnh trạng thái trước khi xóa.")
            entry.destroy!
            renumber_entries!(t, t.entries.order(:entry_number).to_a) if registration_labels_editable?(t)
            refresh_registration_labels!(t)
            log_change!(t, "Xóa STT #{entry.entry_number}", before, {}, reason)
            next
          when "swap"
            other = t.entries.find_by!(entry_number: parse_number(params[:other_number]))
            check!(other.id != entry.id && other.received_at.nil? && entry.seat && other.seat , "Hai suất phải có ô và chưa nhận.")
            check!(!t.seat_assignments.booked.where(seat: [entry.seat, other.seat]).exists?, "Ô đã được nhận.")
            reason = correction_reason!
            first, second = entry.seat, other.seat
            entry.update!(seat: nil)
            other.update!(seat: first)
            entry.update!(seat: second)
            log_change!(t, "Đổi ô STT #{entry.entry_number} ↔ #{other.entry_number}", { first: first, second: second }, { first: second, second: first }, reason)
          when "attendance"
            status = params[:attendance].to_s
            check!(%w[waiting arrived absent].include?(status), "Trạng thái kiểm phiếu không hợp lệ.")
            entry.update!(attendance: status, checked_in_at: (Time.current if status == "arrived"), seat: (entry.seat if status == "arrived"))
          when "assign"
            n = parse_number(params[:seat])
            check!(n.between?(1, t.capacity) && !t.excluded_seat?(n), "Chọn ô được thi đấu.")
            check!(!t.entries.where.not(id: entry.id).exists?(seat: n) && !t.seat_assignments.booked.exists?(seat: n), "Ô đã có suất khác hoặc đã được nhận.")
            entry.update!(seat: n)
          when "unassign"
            entry.update!(seat: nil)
          when "payment"
            amounts = {}
            %i[fee_due recorded_paid].each do |key|
              amounts[key] = params[key].present? ? parse_number(params[key]) : nil if params.key?(key)
            end
            entry.update!(payment_status: params[:payment_status].to_s, deposit: parse_number(params[:deposit].presence || "0"), sessions: parse_number(params[:sessions].presence || "1"), **amounts)
          else
            raise RuleViolation, "Thao tác danh sách không hợp lệ."
          end
          log_change!(t, "Cập nhật STT #{entry.entry_number} (#{operation})", before, entry.attributes.slice("attendance", "seat", "payment_status", "deposit", "sessions", "fee_due", "recorded_paid"))
        end
      end
      success
    end

    def review_weighing
      with_visible_tournament_lock do
        t = @tournament
        check!(t.competition? && %w[running settling].include?(t.status), "Chỉ xét cá khi thi đấu hoặc tổng kết.")
        r = t.weighings.valid_records.find(params[:weighing_id])
        check_manager_reward_fish!(r)
        state = params[:review_status].to_s
        check!(%w[automatic valid pending invalid].include?(state), "Trạng thái xét cá không hợp lệ.")
        reason = correction_reason!
        before = snapshot_weighing(r)
        r.assign_attributes(review_status: state, review_reason: reason, reviewed_by_id: current_user.id, reviewed_at: Time.current)
        note = record_qualification_note(t, r)
        r.update!(qualified: note.nil?, qualification_note: note)
        log_change!(t, "Xác nhận tính hợp lệ cá ##{r.id}", before, snapshot_weighing(r), reason)
        reconcile_manual_awards!(t)
        GiftAllocation.refresh!(t)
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
        check!(seat.between?(1, t.capacity) && !t.excluded_seat?(seat), "Ô câu không tồn tại hoặc không thi đấu.")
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
        qualification = review_note(r) || qualification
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
          check!(stock.nil? || stock >= p.grants.active.count, "Số quà không được thấp hơn số đã ghi nhận, kể cả chờ duyệt và chờ trao.")
          if p.persisted? && (operation == "stock" || (operation.nil? && p.grants.exists?))
            old_stock = p.stock
            p.update!(stock: stock)
            log_change!(t, "Điều chỉnh tổng quà ##{p.id}", { stock: old_stock }, { stock: p.stock })
          else
            before = p.persisted? ? p.current_rule.merge("stock" => p.stock) : {}
            check!(p.rule_history.size < 500 || !p.persisted?, "Đã đạt giới hạn lịch sử điều chỉnh.")
            attrs = { title: params[:title].to_s.strip, reward: params[:reward].to_s.strip,
              starts_at: parse_datetime(params[:starts_at]), ends_at: parse_datetime(params[:ends_at]),
              stock: stock, species: params[:species].to_s.strip.presence,
              min_weight_grams: parse_kg(params[:min_weight_kg].presence || "0"),
              fish_per_gift: parse_number(params[:fish_per_gift].presence || "1"),
              seat_limit: params[:seat_limit].presence && parse_number(params[:seat_limit]),
              manual: params[:manual] == "true", stackable: params[:stackable] != "false" }
            edit = p.persisted?
            p.revise!(attrs, Time.current)
            log_change!(t, "Điều chỉnh chương trình quà ##{p.id}", before, p.current_rule.merge("stock" => p.stock)) if edit
          end
        end
        GiftAllocation.refresh!(t)
      end
      success
    end

    def gift_deliver
      with_visible_tournament_lock do
        t = @tournament
        p = t.gift_programs.find(params[:gift_id])
        operation = params[:operation].to_s
        if %w[approve_batch deliver_batch adjust].include?(operation)
          key = params[:request_key].to_s
          check!(/\A[a-zA-Z0-9-]{16,64}\z/.match?(key), "Mã yêu cầu không hợp lệ.")
          raw = params[:grant_ids].to_s
          check!(raw.length <= 150_000 && raw.match?(/\A\d+(,\d+)*\z/), "Chọn ít nhất một phần quà hợp lệ.")
          ids = raw.split(",").map(&:to_i).uniq.sort
          check!(ids.length <= 10000, "Tối đa 10.000 phần mỗi thao tác.")
          signature = { "grant_ids" => ids, "operation" => operation, "delta" => params[:delta].to_s, "reason" => params[:reason].to_s.strip }
          action = "Quản lý lượt quà ##{p.id}"
          previous = t.change_logs.where(action: action, actor_id: current_user.id).where("after_data ->> 'request_key' = ?", key).first
          if previous
            check!(previous.after_data["signature"] == signature, "Yêu cầu đã dùng với nội dung khác.")
            next
          end
          grants = p.grants.where(id: ids).order(:id).to_a
          check!(grants.length == ids.length, "Danh sách quà đã thay đổi. Tải lại trước khi xác nhận.")
          now = Time.current
          if operation == "adjust"
            reason = correction_reason!
            GiftAllocation.refresh!(t)
            grants = p.grants.where(id: ids).order(:id).to_a
            check!(grants.length == ids.length && grants.none?(&:revoked_at), "Danh sách quà đã thay đổi. Tải lại.")
            group = grants.map { |g| [g.session_key, g.reward_label, g.title_label] }.uniq
            check!(group.length == 1 && group.first.first.present?, "Chỉ điều chỉnh một lượt câu và một loại quà mỗi lần.")
            session, reward, title = group.first
            matching = p.grants.active.where(session_key: session, reward_snapshot: reward, title_snapshot: title).to_a
            check!(matching.map(&:id).sort == ids, "Có quà mới hoặc thay đổi. Tải lại trước khi điều chỉnh.")
            delta = Integer(params[:delta].to_s, exception: false)
            check!(delta && delta != 0 && delta.abs <= 1000, "Điều chỉnh từ 1 đến 1.000 phần.")
            if delta.positive?
              check!(p.stock.nil? || p.grants.active.count + delta <= p.stock, "Không đủ quà. Hãy bổ sung tổng số trước.")
              anchor = grants.last
              delta.times do
                p.grants.create!(seat: anchor.seat, fish_ids: [], manual_adjustment: true, locked_entitlement: true,
                  approved: !p.manual, session_key: session, recipient_snapshot: anchor.recipient_snapshot,
                  reward_snapshot: reward, title_snapshot: title, stackable_snapshot: p.stackable)
              end
            else
              removable = grants.reject(&:delivered_at).sort_by { |g| [g.approved ? 1 : 0, -g.id] }
              check!(removable.length >= -delta, "Không giảm quá số quà chưa trao.")
              removable.first(-delta).each { |g| g.update!(revoked_at: now, locked_entitlement: true) }
            end
            log_change!(t, action, { total: matching.size }, { request_key: key, signature: signature, seat: grants.last.seat,
              reward: reward, gift_id: p.id, operation: operation, total: matching.size + delta, delta: delta }, reason)
          else
            check!(grants.none?(&:revoked_at), "Có quà đã hủy. Tải lại trước khi xác nhận.")
            if operation == "approve_batch"
              changed = grants.reject { |g| g.approved || g.delivered_at }
              changed.each { |g| g.update!(approved: true, approved_by_id: current_user.id, approved_at: now) }
            else
              check!(grants.all?(&:approved), "Hãy duyệt tất cả phần quà được chọn trước.")
              changed = grants.reject(&:delivered_at)
              changed.each { |g| g.update!(delivered_at: now, delivered_by_id: current_user.id) }
            end
            log_change!(t, action, {}, { request_key: key, signature: signature, gift_id: p.id, affected: changed.size,
              reward: changed.map(&:reward_label).uniq.join(", "), seats: changed.map(&:seat).uniq.sort.join(", "), operation: operation })
          end
        elsif operation == "deliver_all"
          # Compatibility with older clients. New clients submit explicit IDs.
          count = p.grants.active.where(approved: true, delivered_at: nil).update_all(delivered_at: Time.current, delivered_by_id: current_user.id, updated_at: Time.current)
          log_change!(t, "Trao tất cả quà", {}, { gift_id: p.id, affected: count })
        else
          g = p.grants.active.find(params[:grant_id])
          check!(!g.delivered_at, "Quà này đã trao.")
          case operation
          when "approve"
            g.update!(approved: true, approved_by_id: current_user.id, approved_at: Time.current)
            log_change!(t, "Duyệt quà", {}, { gift_id: p.id, seat: g.seat, approved: true })
          when "deliver"
            check!(g.approved, "Hãy xác nhận quà trước.")
            g.update!(delivered_at: Time.current, delivered_by_id: current_user.id)
            log_change!(t, "Trao quà", {}, { gift_id: p.id, seat: g.seat, delivered: true, reward: g.reward_label })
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
            p.grants.active.each { |g| out << [safe.call(g.title_label), safe.call(g.reward_label), g.seat, g.fish_ids.length, g.approved, (datetime_display(g.delivered_at) if g.delivered_at)] }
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
    # Result confirmation and physical handover are distinct. The published
    # recipient is frozen into the delivery; a changed winner cannot inherit it.
    def award_delivery
      with_visible_tournament_lock do
        t = @tournament
        check!(t.competition? && t.status == "finished", "Chốt và công bố kết quả trước khi ghi nhận trao giải.")
        category = AwardConfiguration.effective(t).find { |c| c["key"] == params[:award_key] }
        check!(category.present?, "Không tìm thấy hạng mục.")
        key = category["key"]
        result, signature = award_delivery_result(t, category)
        before = t.award_deliveries.deep_dup
        prior = before[key]
        operation = params[:operation].to_s
        note = AwardConfiguration.field(params[:note], 250)
        if operation == "cancel"
          check!(prior.present? && !prior["cancelled_at"] && prior["token"] == params[:delivery_token], "Ghi nhận trao giải cũ đã thay đổi hoặc chưa tồn tại.")
          reason = correction_reason!
          record = prior.merge("cancelled_at" => Time.current.iso8601, "cancelled_by_id" => current_user.id, "cancel_reason" => reason)
        else
          check!(operation == "confirm", "Thao tác trao giải không hợp lệ.")
          check!(result.present? && signature == params[:delivery_token], "Kết quả đã thay đổi, tải lại trước khi trao giải.")
          check!(!prior || prior["cancelled_at"] || prior["token"] == signature, "Hạng mục đã trao theo kết quả cũ. Kiểm tra và hủy xác nhận cũ trước khi ghi nhận mới.")
          reason = correction_reason! if prior && !prior["cancelled_at"]
          record = { "token" => signature, "result" => result, "prize" => category["prize"], "note" => note,
            "delivered_at" => (prior["delivered_at"] if prior && !prior["cancelled_at"]) || Time.current.iso8601,
            "delivered_by_id" => (prior["delivered_by_id"] if prior && !prior["cancelled_at"]) || current_user.id,
            "updated_by_id" => current_user.id, "updated_at" => Time.current.iso8601 }
        end
        t.update!(award_deliveries: before.merge(key => record))
        log_change!(t, "Ghi nhận trao giải: #{category["title"]}", { delivery: prior }, { delivery: record }, reason)
      end
      success
    end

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
          check!(seat.between?(1, t.capacity) && !t.excluded_seat?(seat), "Ô nhận giải không hợp lệ.")
          recipient = AwardConfiguration.field(params[:recipient], 100)
          note = AwardConfiguration.field(params[:note], 500)
          identity = award_session_key!(t, seat)
          if t.one_award_per_seat
            auto = automatic_awards(t, categories)
            used = effective_auto_results(t, categories, auto).values.filter_map { |r| participation(t).row_key(r) }.uniq
            results.each { |key, row| used << participation(t).row_key(row) if key != category["key"] }
            check!(!used.include?(identity), "Lượt câu đã nhận một giải khác.")
          end
          result = { "seat" => seat, "session_key" => identity, "recipient" => recipient, "note" => note,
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
          if delivered
            row["delivered_at"] ||= Time.current.iso8601
            row["delivered_by_id"] ||= current_user.id unless before["delivered"]
            row["delivered_snapshot"] ||= { "title" => (before["delivered"] ? before["title"] : title), "value" => (before["delivered"] ? before["value"] : value) }
          end
        end
        row["updated_by_id"] = current_user.id
        row["updated_at"] = Time.current.iso8601
        t.update!(spontaneous_gifts: rows)
        log_change!(t, "Rung đột xuất #{row['id']}", before, row)
      end
      success
    end

    private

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

    # Public totals aggregate the complete approved, non-revoked ledger, not the
    # 50-row journal. No internal identifiers, recipients or pending approvals
    # are exposed; when session visibility is disabled, merge by physical seat.
    def public_gift_groups(t, grants, sessions, fish)
      flags = Visibility.flags(t)
      return [] unless flags["gifts"] && flags["gift_stock"] && flags["gift_history"] && flags["seats"]
      with_sessions = flags["sessions"] && flags["schedule"]
      groups = grants.select(&:approved).group_by do |g|
        session = with_sessions ? sessions.for_grant(g, fish).first : nil
        [g.seat, session, g.title_label, g.reward_label]
      end
      multiple_rows = groups.keys.group_by(&:first).select { |_seat, keys| keys.size > 1 }.keys
      groups.sort_by { |_key, rows| -rows.map(&:id).max }.map do |(seat, session, title, reward), rows|
        delivered = rows.count(&:delivered_at)
        row = { seat: seat, program_title: title, reward: reward, quantity: rows.size,
                delivered: delivered, pending_delivery: rows.size - delivered }
        if with_sessions && (participation(t).repeated?(seat) || multiple_rows.include?(seat))
          row[:session_ca] = participation(t).ca_label(session)
          row[:session_label] = participation(t).label(session)
        end
        row
      end
    end

    def gift_detail(t, manage)
      programs = t.gift_programs.order(:id).includes(:grants, :photo_upload).to_a
      all = programs.flat_map { |p| p.grants.to_a }
      sessions = GiftAllocation::Sessions.new(t)
      fish = t.weighings.to_a.index_by(&:id)
      actors = manage ? User.where(id: all.flat_map { |g| [g.delivered_by_id, g.approved_by_id] }.compact.uniq).pluck(:id, :username).to_h : {}
      programs.map do |p|
        grants = p.grants.to_a.reject(&:revoked_at)
        delivered = grants.count(&:delivered_at)
        { id: p.id, title: p.title, reward: p.reward, species: (p.species if manage), photo_url: (Discourse.store.cdn_url(p.photo_upload.url) if p.photo_upload && !p.photo_upload.secure?), starts_at: datetime_local(p.starts_at), ends_at: datetime_local(p.ends_at),
          starts_label: datetime_display(p.starts_at), ends_label: datetime_display(p.ends_at), stock: p.stock,
          remaining: p.stock && [p.stock - grants.size, 0].max, allocated: grants.size, delivered: delivered,
          pending_approval: grants.count { |g| !g.delivered_at && !g.approved },
          pending_delivery: grants.count { |g| !g.delivered_at && g.approved },
          public_groups: (public_gift_groups(t, grants, sessions, fish) unless manage),
          stopped: p.stopped_at.present?, confirmed_cutoff: (datetime_local([p.ends_at, p.stopped_at, catch_cutoff(t)].compact.min) if manage), status: (p.stopped_at ? "Đã dừng" : Time.current >= p.ends_at ? "Hết giờ" : p.paused? ? "Tạm dừng" : Time.current < p.starts_at ? "Sắp diễn ra" : p.stock && grants.size >= p.stock ? "Hết quà" : "Đang diễn ra"),
          grants: (manage ? p.grants.to_a.sort_by(&:id) : grants.select(&:approved).sort_by(&:id).last(50)).map { |g|
            row = { time_label: datetime_display(g.delivered_at || g.created_at), id: g.id, seat: g.seat, approved: g.approved, delivered: g.delivered_at.present?, fish_count: g.fish_ids.size, reward: g.reward_label, program_title: g.title_label }
            session, name = sessions.for_grant(g, fish)
            if participation(t).repeated?(g.seat)
              row[:session_label] = participation(t).label(session)
              row[:session_ca] = participation(t).ca_label(session)
            end
            if manage
              catch_record = fish[g.weighing_id]
              row[:catch_time_label] = datetime_display(catch_record.caught_at || catch_record.weighed_at) if catch_record && !catch_record.confirmed_window?
              row[:catch_time_label] = "Xác nhận đúng giờ" if catch_record&.confirmed_window?
              row.merge!(time_label: datetime_display(g.delivered_at || g.created_at), delivered_at: g.delivered_at&.iso8601,
                registered_at: g.created_at.iso8601, revoked_at: g.revoked_at&.iso8601, approved_at: g.approved_at&.iso8601, delivered_by: actors[g.delivered_by_id], approved_by: actors[g.approved_by_id],
                session_key: session, recipient: g.recipient_snapshot.presence || name,
                visit_id: (session.delete_prefix("visit:").to_i if session.start_with?("visit:")),
                revoked: g.revoked_at.present?, manual_adjustment: g.manual_adjustment, fish_ids: g.fish_ids)
            end
            row
          }
        }.merge(manage ? {
          can_pause: %w[open running].include?(t.status) && Time.current >= p.starts_at && Time.current < [p.ends_at, t.ends_at].min && !p.stopped_at && !p.paused? && !p.permanently_stopped,
          can_resume: %w[open running].include?(t.status) && Time.current < [p.ends_at, t.ends_at].min && !p.permanently_stopped && (p.paused? || p.stopped_at.present?),
          can_edit: t.status != "cancelled", min_weight_kg: (p.min_weight_grams / 1000.0).to_s,
          fish_per_gift: p.fish_per_gift, seat_limit: p.seat_limit, manual: p.manual, stackable: p.stackable,
        } : {})
      end
    end

    def operation_statistics(t, manage)
      return {} unless manage
      { occupied: t.seat_assignments.occupied.count, reservations: t.seat_assignments.where(reserved: true).count,
        valid_weighings: t.weighings.valid_records.count, total_grams: combined_total_grams(t),
        gift_count: GiftGrant.active.where(gift_program_id: t.gift_programs.select(:id)).count }
    end

    def transition_live!(target)
      case target
      when "running"
        check!(@tournament.status == "open", "Giải đã được bắt đầu hoặc đã kết thúc.")
        if @tournament.competition? && @tournament.entries.exists?
          incomplete = @tournament.entries.where(received_at: nil).exists?
          check!(!incomplete || params[:entry_confirm] == "true", "Còn suất chưa nhận ô. Xác nhận để bắt đầu.")
        end
        @tournament.update!(status: "running", actual_started_at: Time.current, entry_order_locked_at: @tournament.entry_order_locked_at || Time.current)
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
        if @tournament.competition?
          check!(!@tournament.weighings.valid_records.where(review_status: "pending").exists?, "Còn cá chờ xác nhận hợp lệ. Kiểm tra nhật ký cá trước khi công bố.")
          point_categories = AwardConfiguration.effective(@tournament).select { |category| category["species_points"].present? }
          if point_categories.any?
            ambiguous = @tournament.weighings.valid_records.to_a.any? { |fish| fish.confirmed_window? && point_categories.any? { |c| most_qualification_note(@tournament, fish, c) == "Cần đính chính giờ lên cá để phân định điểm" } }
            check!(!ambiguous, "Còn cá tính điểm chưa có giờ lên cá chính xác. Đính chính giờ hoặc xác nhận không hợp lệ trước khi công bố.")
          end
          finalize_auto_awards!(@tournament)
        end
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

    def quick_check_in!(t, seat, reserved: params[:quick_reserved] == "true", start_at: nil, end_at: nil, name: params[:quick_name])
      row = t.seat_assignments.find_or_initialize_by(seat: seat)
      # Don't overwrite a different operator's check-in/reservation change.
      check!(!row.occupied?, "Ô vừa được nhận bởi người khác. Đóng tùy chọn nhận ô nhanh và kiểm tra lại.")
      check!(row.reserved? == reserved, "Trạng thái đặt ô đã thay đổi. Kiểm tra lại trước khi nhận ô.")
      start_at ||= parse_datetime(params[:quick_start])
      check!(start_at <= Time.current + 60, "Giờ nhận ô thực tế không thể ở tương lai.")
      end_at ||= params[:quick_end].present? ? parse_datetime(params[:quick_end]) : nil
      entry = t.entries.find_by(seat: seat, received_at: nil)
      label = AwardConfiguration.field(name, entry ? 120 : 50)
      label = entry.name if label.blank? && entry
      Entry.mark_received!(t, seat, label) if entry
      label = label.slice(0, 50) if entry
      check!(label.length <= 50, "Tên hiển thị tối đa 50 ký tự.")
      validate_session!(start_at, end_at) if end_at
      validate_check_in_window!(t, start_at)
      if row.checked_out_at && start_at < row.checked_out_at && start_at.to_i / 60 == row.checked_out_at.to_i / 60
        start_at = row.checked_out_at
        validate_session!(start_at, end_at) if end_at
      end
      check!(!row.checked_out_at || start_at >= row.checked_out_at, "Giờ nhận mới không được trùng lượt đã trả ô.")
      Participation.new(t).preserve_before_reuse!(seat) if t.competition? && t.seat_events.exists?(seat: seat)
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
      { id: user.id, username: user.username, name: user.name, avatar_url: owner_info(user)[:avatar_url] }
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
        yield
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
          *Array(t.excluded_seats), t.entries.maximum(:seat),
          *t.manual_award_results.values.map { |r| r["seat"] },
          *t.confirmed_auto_awards.values.filter_map { |r| r.dig("result", "seat") },
        ].compact.max || 0
        check!(attrs[:capacity] - Array(t.excluded_seats).size >= [t.entries.count, t.manual_count].max, "Số ô thi đấu không đủ cho số suất đang có.")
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
      r.attributes.slice("seat", "weight_grams", "species", "weigh_note", "qualified", "qualification_note", "void_reason", "photo_upload_id", "review_status", "review_reason", "reviewed_by_id", "reviewed_at")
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
      used = effective_auto_results(t, categories, auto).values.filter_map { |r| participation(t).row_key(r) }.uniq
      before = t.manual_award_results.deep_dup
      remaining = before.reject { |_key, result| used.include?(participation(t).row_key(result)) }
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
        check!(categories.present? && categories.none? { |c| !AwardConfiguration.manual?(c) && (%w[biggest smallest total nearest].include?(c["kind"]) || ((c["min_weight_grams"] || 0).positive? || c["max_weight_grams"] || c["strict_min"])) }, "Chế độ số lượng chỉ dùng hạng mục không yêu cầu cân; chọn kết hợp nếu có giải theo trọng lượng.")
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

    def award_delivery_result(t, category)
      key = category["key"]
      result = AwardConfiguration.manual?(category) ? t.manual_award_results[key] : t.confirmed_auto_awards.dig(key, "result")
      return [nil, nil] if result.blank?
      row = result.stringify_keys
      identity = participation(t).row_key(row)
      # Only the current official result can receive a new handover, including
      # explicit corrections to the person, prize, fish and session.
      fields = row.except("confirmed_by_id").sort.to_h
      signature = Digest::SHA256.hexdigest([key, category["prize"], identity, fields].to_json)
      [fields.merge("session_key" => identity), signature]
    end

    def award_session_key!(t, seat)
      sessions = participation(t)
      choices = sessions.choices(seat)
      requested = params[:session_key].to_s
      check!(requested.blank? || choices.key?(requested), "Lượt nhận giải không còn hợp lệ.")
      check!(choices.size <= 1 || requested.present?, "Ô có nhiều lượt câu. Chọn đúng lượt nhận giải.")
      requested.presence || choices.keys.first || "legacy-seat:#{seat}"
    end


    # Confirmation is separate from the fish journal. A manual decision never
    # fabricates a weigh-in or increments catch/gift totals.


    def effective_auto_results(t, categories, auto)
      auto[:results].transform_keys(&:to_s).each_with_object({}) do |(key, candidate), result|
        category = categories.find { |c| c["key"] == key }
        snapshot = t.confirmed_auto_awards[key]
        result[key] = auto_award_current?(t, category, candidate, snapshot) ? snapshot["result"]&.symbolize_keys : candidate
      end
    end

    def auto_award_snapshot(t, category, candidate, result)
      preserved = result && (t.confirmed_auto_awards.dig(category["key"], "preserved_visit") || participation(t).repeated?(result[:seat]))
      { "token" => auto_award_token(t, category, candidate), "result" => result&.stringify_keys, "preserved_visit" => !!preserved, "preserved_signature" => (preserved_signature(t, category, result) if preserved),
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
        check!(seat.between?(1, t.capacity) && !t.excluded_seat?(seat), "Ô nhận giải không hợp lệ.")
        result = { seat: seat, session_key: award_session_key!(t, seat) }
        if category["kind"] == "most"
          check!(category["species_points"].blank?, "Giải điểm quy đổi cần đính chính cá nguồn rồi xác nhận theo xếp hạng.")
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
        result = candidate.slice(:id, :seat, :weight_grams, :fish_count, :species, :caught_at, :weighed_at, :catch_time_confirmed, :session_key, :score, :species_counts)
      end
      if t.one_award_per_seat
        used = effective_auto_results(t, categories, auto).except(key).values.filter_map { |r| participation(t).row_key(r) }
        used += t.manual_award_results.values.filter_map { |r| participation(t).row_key(r) }
        check!(!used.include?(participation(t).row_key(result)), "Ô đã nhận hạng mục khác. Kiểm tra quy tắc mỗi ô một giải.")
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
          result = candidate&.slice(:id, :seat, :weight_grams, :fish_count, :species, :caught_at, :weighed_at, :catch_time_confirmed, :session_key, :score, :species_counts)
          updated[key] = auto_award_snapshot(t, category, candidate, result)
        end
      end
      if t.one_award_per_seat
        seats = updated.values.filter_map { |row| participation(t).row_key(row["result"], confirmed_at: row["confirmed_at"]) } + t.manual_award_results.values.filter_map { |r| participation(t).row_key(r) }
        check!(seats.uniq.length == seats.length, "Có ô nhận nhiều giải. Vui lòng sửa kết quả trước khi công bố.")
      end
      t.update!(confirmed_auto_awards: updated)
      log_change!(t, "Chốt kết quả tự động", before, updated)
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
            allocated = program.grants.active.count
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
        mode: t.mode, program_kind: t.program_kind, competition: t.competition?, pond_slug: t.pond&.slug, pond_path: t.pond && "/giai-dau?pond=#{t.pond.slug}", available_count: [t.capacity - Array(t.excluded_seats).size - count, 0].max,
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
      data = raw_detail(t, manage)
      if t.live?
        add_manager_public_names!(data, t)
        decorate_participations!(data, t, manage)
      end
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
        if t.live? && t.competition?
          entries = t.entries.order(:entry_number).to_a
          receipt_visits = {}
          receipt_lines = {}
          if defined?(::SoraeManager::Visit) && defined?(::SoraeManager::Line) && t.pond_id && manager_links(t)
            ids = entries.filter_map(&:manager_visit_id)
            receipt_visits = ::SoraeManager::Visit.where(id: manager_links(t).where(visit_id: ids).select(:visit_id)).index_by(&:id)
            receipt_lines = ::SoraeManager::Line.where(visit_id: receipt_visits.keys, kind: "fishing", voided_at: nil).order(:id).group_by(&:visit_id)
          end
          data[:competition_entries] = entries.map do |e|
            row = e.attributes.slice("id", "entry_number", "group_key", "group_name", "name", "registrant_name", "actual_angler", "phone", "sessions", "deposit", "fee_due", "recorded_paid", "payment_status", "attendance", "seat", "received_at", "checked_in_at")
            if (visit = receipt_visits[e.manager_visit_id])
              line = receipt_lines[visit.id]&.first
              row.merge!(receipt_started_at: datetime_local(visit.started_at), receipt_ends_at: datetime_local(visit.ends_at), receipt_plan_id: line&.source_id, receipt_plan_name: line&.name, receipt_minutes: line&.minutes, receipt_price: line && line.unit_price * line.quantity)
            end
            row
          end
          data[:attendance_closed_at] = t.attendance_closed_at
          data[:entry_order_locked_at] = t.entry_order_locked_at
          data[:public_entry_list] = t.public_entry_list
          data[:manager_batch_supported] = t.manager_managed? && owner_manager?(t) && defined?(::SoraeManager::Operations) && ::SoraeManager::Operations.const_defined?(:MIXED_COMPETITION_BATCH, false) && ::SoraeManager::Operations::MIXED_COMPETITION_BATCH
          data[:protected_seats] = (t.seat_assignments.booked.pluck(:seat) + t.seat_events.pluck(:seat) + t.weighings.pluck(:seat) + t.entries.where.not(seat: nil).pluck(:seat)).uniq
          data[:excluded_seats] = t.excluded_seats
          data[:pending_reviews] = t.weighings.valid_records.where(review_status: "pending").count
        end
        data[:can_manage_operators] = owner_manager?(t)
        data[:can_manage_privacy] = owner_manager?(t)
        data.merge(display: Visibility::FIELDS.index_with { true }, visibility_mode: t.visibility_mode,
          visibility_fields: Visibility.flags(t), share_path: Visibility.share_path(t))
      else
        result = Visibility.filter(data, t)
        flags = Visibility.flags(t)
        if t.live? && t.competition? && t.public_entry_list && flags["names"] && flags["seats"] && flags["booked"] && params[:tv] != "true"
          result[:public_competition_entries] = t.entries.order(:entry_number).map { |e| e.attributes.slice("entry_number", "name", "seat").merge("name" => e.actual_angler.presence || e.name) }
        end
        result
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
        identity = row[:session_key] || row["session_key"]
        if identity.to_s.start_with?("visit:")
          name_for_ids.call([identity.split(":").last.to_i])
        elsif identity.present?
          nil
        elsif record && record[1] == seat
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

    def decorate_participations!(data, t, manage)
      sessions = participation(t)
      rows = %i[history ranking count_ranking].flat_map { |key| Array(data[key]) }
      rows += Array(data[:category_rankings]).flat_map { |g| Array(g[:rows]) }
      rows += %i[biggest smallest most].filter_map { |key| data[key] }
      rows += Array(data[:awards]).filter_map { |a| a["result"] }
      rows.each do |row|
        key = sessions.row_key(row)
        sessions.decorate(row, key)
        # No real visit ID is public. Session labels are separately permission-filtered.
      end
      if manage
        data[:award_session_choices] = (1..t.capacity).each_with_object({}) do |seat, out|
          choices = sessions.choices(seat)
          next unless choices.size > 1
          out[seat] = choices.map { |key,r| {key: key, label: [r[:name], sessions.label(key)].compact.join(" · ")} }
        end
      end
      Array(data[:spontaneous_gifts]).each do |gift|
        seat = gift["seat"].to_i
        next unless sessions.repeated?(seat)
        stamp = Time.iso8601(gift["session_key"].to_s) rescue nil
        matching = sessions.choices(seat).select { |_,r| stamp && r[:start]&.to_i == stamp.to_i }
        key = matching.keys.one? ? matching.keys.first : "legacy-seat:#{seat}"
        gift["session_label"] = sessions.label(key)
        gift["session_ca"] = sessions.ca_label(key)
      end
      all_valid = t.weighings.valid_records.includes(:photo_upload).to_a.group_by { |r| [r.seat, sessions.key_for(r)] }
      delivered_grants = GiftGrant.where(gift_program_id: t.gift_programs.select(:id), revoked_at: nil).where.not(delivered_at: nil).group(:seat,:session_key).count
      data[:repeated_visit_results] = []
      Array(data[:seats]).each do |row|
        seat = row[:number]
        next unless sessions.repeated?(seat)
        current = sessions.current_key(seat)
        sessions.choices(seat).each do |key, info|
          fish = all_valid.fetch([seat,key], [])
          awards = Array(data[:awards]).filter_map do |a|
            result = a["result"]
            a["key"] if result && (result[:seat] || result["seat"]) == seat && sessions.row_key(result) == key
          end
          gifts = delivered_grants.fetch([seat,key],0)
          if info[:start]
            gifts += t.spontaneous_gifts.count do |g|
              next false unless g["seat"].to_i == seat && g["delivered"] && !g["cancelled"]
              stamp = Time.iso8601(g["session_key"].to_s) rescue nil
              stamp && info[:start].to_i == stamp.to_i && sessions.choices(seat).values.count { |r| r[:start]&.to_i == stamp.to_i } == 1
            end
          end
          data[:repeated_visit_results] << {seat: seat, session_label: sessions.label(key), public_angler: info[:name], fish_count: fish.size,
            delivered_gifts: gifts, award_keys: awards}
        end
        next unless row[:occupied] && current
        fish = all_valid.fetch([seat,current], [])
        row[:count] = fish.size
        row[:fish_summary] = fish.group_by(&:species).map do |species, list|
          weighted = list.filter_map(&:weight_grams)
          {species: species, count: list.size, grams: t.recording_mode == "count" || weighted.empty? ? nil : weighted.sum, unweighed: t.recording_mode == "count" ? nil : list.size - weighted.size}
        end
        row[:historical_results] = true
        row[:historical_award_keys] = Array(data[:awards]).filter_map do |a|
          result = a["result"]
          a["key"] if result && (result[:seat] || result["seat"]) == seat && sessions.row_key(result) != current
        end
        row[:photo_url] = nil
        latest = fish.select { |r| r.photo_upload && !r.photo_upload.secure? }.max_by(&:weighed_at)
        row[:photo_url] = Discourse.store.cdn_url(latest.photo_upload.url) if latest
      end
      unless manage
        rows.each { |row| row.delete(:session_key); row.delete("session_key") }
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


    def live_detail(t, manage)
      valid = t.weighings.valid_records
      eligible = t.weighings.eligible
      # Only the best eligible fish per seat belongs on the overall ranking.
      categories = t.competition? ? AwardConfiguration.effective(t) : []
      kinds = categories.map { |c| c["kind"] }
      direction = kinds.include?("smallest") && !kinds.include?("biggest") ? :asc : :desc
      sessions = participation(t)
      best = eligible.where.not(weight_grams: nil).includes(:photo_upload).to_a
        .sort_by { |r| [direction == :asc ? r.weight_grams : -r.weight_grams, r.weighed_at, r.id] }
        .uniq { |r| sessions.key_for(r) }
      category_rankings = []
      seat_weight_rankings = {}
      if t.competition? && t.recording_mode != "count"
        all_weighted = valid.where.not(weight_grams: nil).includes(:photo_upload).to_a
        %w[biggest smallest].each do |kind|
          candidates = categories.select { |category| category["kind"] == kind }
          (candidates.presence || [nil]).each_with_index do |c, index|
            pool = all_weighted.select do |r|
              eligible_for_category = c.nil? || c["min_weight_grams"].nil? ? r.qualified : record_qualification_note(t, r, minimum: c["min_weight_grams"]).nil?
              eligible_for_category && (!c || weight_range_note(t, r, c).nil?) && !review_note(r) && SpeciesMatch.allowed?(c&.dig("species"), r.species)
            end
            sorted = pool.sort_by { |r| [kind == "smallest" ? r.weight_grams : -r.weight_grams, (c&.dig("tie_break") == "latest" ? -1 : 1) * (r.caught_at || r.weighed_at).to_f, r.id] }
            rows = sorted.uniq { |r| sessions.key_for(r) }.each_with_index.map { |r,i| weighing_row(r).merge(rank: i + 1, session_key: sessions.key_for(r)) }
            seat_weight_rankings[kind] = rows.reverse.index_by { |r| r[:seat] } if index.zero?
            category_rankings << { kind: kind, key: c["key"], title: c["title"], rows: rows } if c
          end
        end
      end
      automatic = automatic_awards(t, categories, eligible)
      effective = effective_auto_results(t, categories, automatic)
      biggest, smallest, most = %w[biggest smallest most].map do |kind|
        categories.select { |c| c["kind"] == kind }.filter_map { |c| effective[c["key"]] }.first
      end
      count_ranking = automatic[:count_ranking]
      count_by_seat = count_ranking.reverse.index_by { |r| r[:seat] }
      manual_results = t.manual_award_results || {}
      prize_images = t.media_items.where(kind: "prize_photo").includes(:upload).index_by(&:award_key)
      awards = categories.map do |category|
        result = if AwardConfiguration.manual?(category)
          value = manual_results[category["key"]]
          value && value.except("confirmed_by_id").dup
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
        if t.status == "finished"
          delivery_result, delivery_token = award_delivery_result(t, category)
          delivery = t.award_deliveries[category["key"]]
          current = delivery && !delivery["cancelled_at"] && delivery["token"] == delivery_token
          row["delivered"] = !!current
          row["delivery_conflict"] = !!(delivery && !delivery["cancelled_at"] && !current) if manage
          row["delivery_token"] = delivery_token if manage && delivery_result
          row["delivery_cancel_token"] = delivery["token"] if manage && delivery && !delivery["cancelled_at"]
          row["delivery_note"] = delivery["note"] if manage && current
          row["delivery_label"] = datetime_display(Time.iso8601(delivery["delivered_at"])) if current
        end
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
      best_by_seat = best.reverse.index_by(&:seat)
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
      top_ranks = kinds.include?("biggest") ? best.first(3).each_with_index.to_a.reverse.to_h { |r, i| [r.seat, i + 1] } : {}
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
      spontaneous_actors = manage ? User.where(id: t.spontaneous_gifts.filter_map { |g| g["delivered_by_id"] }.uniq).pluck(:id, :username).to_h : {}

      summary(t).merge(
        rules: t.rules, rules_blocks: rules_detail(t), rules_html: (PrettyText.cook(t.rules) if t.rules_markdown && t.rules_blocks.blank?), change_logs: manage ? change_log_detail(t) : [], rules_markdown: t.rules_markdown, prizes: t.prizes, prizes_markdown: t.prizes_markdown, prizes_html: (PrettyText.cook(t.prizes) if t.prizes_markdown && t.prizes.present?), can_manage: manage, can_edit: manage,
        can_edit_full: manage && t.status == "open" && !t.weighings.exists? && !t.registrations.exists?,
        can_edit_scoring: manage && %w[open running settling].include?(t.status),
        can_edit_schedule: manage && t.schedule_editable?,
        seat_warning_minutes: t.seat_warning_minutes, catch_cutoff_iso: (catch_cutoff(t).iso8601 if manage),
        manual_count: t.manual_count, occupied_count: occupied.size, reserved_count: reserved.size, booked_count: occupied.size + reserved.size,
        vacant_count: t.capacity - Array(t.excluded_seats).size - occupied.size - reserved.size,
        competition_capacity: t.capacity - Array(t.excluded_seats).size,
        recording_mode: t.recording_mode,
        award_mode: t.award_mode,
        award_biggest: t.award_biggest, award_smallest: t.award_smallest,
        award_delivery_summary: (manage && t.status == "finished" ? { total: awards.count { |a| a["result"] }, delivered: awards.count { |a| a["delivered"] }, conflicts: awards.count { |a| a["delivery_conflict"] } } : nil),
        award_categories: categories, awards: awards, gifts: gift_detail(t, manage), recurrence_days: manage ? t.recurrence_days : [], recurrence_auto: manage && t.recurrence_auto,
        operations: operation_statistics(t, manage),
        total_grams: (combined_total_grams(t) if t.recording_mode == "weight" || valid.where.not(weight_grams: nil).exists? || bulk_scope.exists?),
        bulk_weights: bulk_history.order(id: :desc).limit(50).map { |g| bulk_weight_row(g, manage) },
        weighed_count: valid.where.not(weight_grams: nil).count, bulk_only_count: bulk_only_count,
        spontaneous_gifts: manage ? t.spontaneous_gifts.map { |g| g.merge("delivered_by" => spontaneous_actors[g["delivered_by_id"]]) } : t.spontaneous_gifts.reject { |g| g["cancelled"] }.map(&:dup),

        show_biggest: kinds.include?("biggest"), show_smallest: kinds.include?("smallest"),
        points_ranking: primary_most && primary_most["species_points"].present?,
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
        ranking: t.competition? ? best.each_with_index.map { |r, i| weighing_row(r).merge(rank: i + 1, session_key: sessions.key_for(r)) } : [],
        seats: (1..t.capacity).map do |n|
          person = occupied[n]
          photo = photo_by_seat[n]&.photo_upload
          {
            number: n, excluded: t.excluded_seat?(n), fish_summary: seat_species.fetch(n, []), manager_linked: manage && (manager_seats.include?(n) || manager_reservations.include?(n)), count: seat_counts.fetch(n, 0), delivered_gifts: delivered_by_seat.fetch(n, 0),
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
            eligible_fish_count: count_by_seat[n]&.dig(:fish_count) || 0, score: count_by_seat[n]&.dig(:score), count_rank: count_by_seat[n]&.dig(:rank),
            most_winner: most&.dig(:seat) == n,
            manual_awards: awards.filter_map { |award| award["title"] if award["manual"] && award["result"]&.dig("seat") == n },
            auto_awards: awards.filter_map { |award| award["title"] if !award["manual"] && award["result"]&.dig(:seat) == n },
            min_weight_grams: smallest&.dig(:seat) == n ? smallest[:weight_grams] : nil,
            photo_url: photo && !photo.secure? ? Discourse.store.cdn_url(photo.url) : nil,
          }
        end,
        history: history.includes(:photo_upload).order(weighed_at: :desc, id: :desc).limit(50).map do |r|
          row = weighing_row(r).merge(session_key: sessions.key_for(r))
          row[:in_bulk_weight] = bulk_members.include?(r.id) if manage
          if manage
            row[:review_status] = r.review_status
            row[:review_reason] = r.review_reason
          end
          if primary_most && !r.voided_at
            note = most_qualification_note(t, r, primary_most)
            row[:count_eligible] = note.nil?
            row[:count_reason] = note
            row[:score] = note.nil? ? points_for(primary_most, r) : 0 if primary_most["species_points"].present?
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
