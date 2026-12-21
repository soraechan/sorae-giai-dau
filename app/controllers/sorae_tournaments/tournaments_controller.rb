# frozen_string_literal: true

require "base64"
require "tempfile"
require "bigdecimal"
require "json"

module ::SoraeTournaments
  class TournamentsController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    requires_login except: [:index, :show, :slug_show, :pond_tournament]
    before_action :load_tournament, except: [:index, :create, :slug_show, :restore]
    before_action :require_manager, only: [:destroy, :update, :update_info, :add_media, :remove_media, :decision, :result, :transition, :draw, :live_count, :weigh, :void_weighing, :correct_weighing, :seat_status, :manual_award]
    before_action :require_registered_mode, only: [:register, :withdraw, :decision, :result, :draw]
    before_action :require_live_mode, only: [:live_count, :weigh, :void_weighing, :correct_weighing, :seat_status, :manual_award]
    before_action :require_active_user, except: [:index, :show, :slug_show, :pond_tournament]
    rescue_from ActiveRecord::RecordInvalid, with: :validation_error
    rescue_from ArgumentError, with: :invalid_value

    STATUS_TEXT = {
      "open" => "Mở đăng ký",
      "closed" => "Đã chốt danh sách",
      "running" => "Đang thi đấu",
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
      trash = params[:trash] == "true"
      require_active_user if trash
      raise Discourse::InvalidAccess if trash && !can_create?
      scope = (trash ? Tournament.trashed.order(deleted_at: :desc, id: :desc) :
        Tournament.visible.order(created_at: :desc, id: :desc)).includes(:owner)
      scope = scope.where(owner_id: current_user.id) if trash && !site_admin?
      items = scope.offset((page - 1) * 30).limit(31).to_a
      counts = Registration.where(tournament_id: items.map(&:id), status: "approved").group(:tournament_id).count
      rows = items.first(30).map do |t|
        row = summary(t, counts.fetch(t.id, 0))
        trash ? row.merge(deleted_label: datetime_display(t.deleted_at)) : row
      end
      render json: {
        items: rows,
        can_create: !trash && can_create?,
        can_manage_trash: can_create?,
        trash: trash,
        logged_in: current_user.present?,
        page: page,
        has_more: items.length > 30,
      }
    end

    def show
      render json: detail(@tournament)
    end

    def create
      raise Discourse::InvalidAccess unless can_create?
      t = nil
      Tournament.transaction do
        t = Tournament.create!(tournament_params.merge(owner_id: current_user.id, status: "open"))
        apply_rules_editor!(t)
      end
      render json: { id: t.id, public_path: tournament_path(t) }, status: :created
    rescue ActiveRecord::RecordNotUnique
      raise RuleViolation, "Đường dẫn giải vừa được sử dụng. Vui lòng thử lại."
    end

    # Public, stable slug; legacy pond profile URLs lead back to the flat list.
    def slug_show
      t = Tournament.find_by(public_slug: params[:tournament_slug])
      if t
        raise Discourse::NotFound if t.deleted_at.present?
        return render("default/empty") unless request.format.json? || request.xhr?
        return render json: detail(t)
      end
      if Pond.exists?(slug: params[:tournament_slug])
        return index if request.format.json? || request.xhr?
        return redirect_to("/giai-dau")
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
        check!(params[:confirm] == "true", "Hãy xác nhận xóa giải đấu.")
        @tournament.update!(deleted_at: Time.current, deleted_by_id: current_user.id)
        log_change!(@tournament, "Xóa giải vào thùng rác", {}, { deleted_at: @tournament.deleted_at.iso8601 })
      end
      success
    end

    def restore
      t = Tournament.trashed.find_by(id: params[:id])
      raise Discourse::NotFound unless t
      raise Discourse::InvalidAccess unless manager?(t)
      t.with_lock do
        raise Discourse::NotFound if t.deleted_at.nil?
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
        if @tournament.mode != attrs[:mode]
          check!(@tournament.manual_count.zero? && !@tournament.seat_events.exists?, "Giải đã có suất đặt hoặc lịch sử nhận ô. Không thể đổi chế độ.")
        end
        validate_schedule_changes!(attrs)
        previous = snapshot_event(@tournament)
        @tournament.update!(attrs)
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
          :rules, :prizes, :award_biggest, :award_smallest, :seat_warning_minutes, :award_categories_json,
          :starts_at, :ends_at, :capacity, :rules_editor_json).to_h.symbolize_keys
        attrs.delete(:rules_editor_json)
        attrs[:starts_at] = parse_datetime(attrs[:starts_at]) if attrs.key?(:starts_at)
        attrs[:ends_at] = parse_datetime(attrs[:ends_at]) if attrs.key?(:ends_at)
        attrs[:capacity] = parse_number(attrs[:capacity]) if attrs.key?(:capacity)
        validate_schedule_changes!(attrs)
        attrs[:fee_text] = attrs[:fee_text].to_s.strip.presence if attrs.key?(:fee_text)
        attrs[:fee_vnd] = 0 if attrs.key?(:fee_text)
        attrs[:seat_warning_minutes] = parse_number(attrs[:seat_warning_minutes]) if attrs.key?(:seat_warning_minutes)
        if attrs.key?(:award_categories_json)
          check!(@tournament.live?, "Hạng mục này chỉ dành cho giải trực tiếp.")
          proposed = parse_award_config(attrs.delete(:award_categories_json))
          current = AwardConfiguration.effective(@tournament)
          check!(current.map { |c| c.except("prize") } == proposed.map { |c| c.except("prize") },
            "Sau khi khóa thể thức, chỉ được sửa nội dung phần thưởng, không đổi hạng mục hoặc tiêu chí.")
          attrs.merge!(award_config_attrs(proposed))
        end
        previous = snapshot_event(@tournament)
        @tournament.update!(attrs)
        apply_rules_editor!(@tournament)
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

    def register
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
        check!(count >= @tournament.seat_assignments.occupied.count, "Số ô đã đặt không được thấp hơn số ô đang có người ngồi. Hãy trả ô trước.")
        @tournament.update!(manual_count: count)
      end
      success
    end

    # Occupancy is independent of catch history and the manually entered booking count.
    # Serialize all state transitions with the same tournament row lock as bookings/weighing.
    def seat_status
      with_visible_tournament_lock do
        check!(%w[open running].include?(@tournament.status), "Giải đã kết thúc hoặc đã hủy.")
        seat = parse_number(params[:seat])
        check!(seat.between?(1, @tournament.capacity), "Ô câu không tồn tại.")
        action = params[:seat_action]
        check!(%w[check_in check_out edit_session extend_session new_session].include?(action),
          "Không được đổi ô trong ca. Hãy nối ca tại chỗ hoặc nhận ca mới sau khi ca cũ hết giờ.")
        now = Time.current
        actor = current_user.id
        row = @tournament.seat_assignments.find_or_initialize_by(seat: seat)
        target = nil
        label = row.angler_label
        session_start = row.session_starts_at
        session_end = row.session_ends_at

        case action
        when "check_in"
          check!(!row.occupied?, "Ô này đang có người ngồi.")
          label = params[:angler_label].to_s.strip.presence
          check!(label.nil? || label.length <= 50, "Tên hiển thị tối đa 50 ký tự.")
          # Keep API compatibility with previous versions; old entries without an end time need manual completion.
          session_start = params[:session_starts_at].present? ? parse_datetime(params[:session_starts_at]) : now
          session_end = params[:session_ends_at].present? ? parse_datetime(params[:session_ends_at]) : nil
          validate_session!(session_start, session_end) if session_end
          row.update!(occupied: true, angler_label: label, checked_in_at: now, checked_out_at: nil, updated_by_id: actor,
            session_starts_at: session_start, session_ends_at: session_end)
          occupied_count = @tournament.seat_assignments.occupied.count
          @tournament.update!(manual_count: occupied_count) if occupied_count > @tournament.manual_count
        when "check_out"
          check!(row.persisted? && row.occupied?, "Ô này chưa có người ngồi.")
          row.update!(occupied: false, angler_label: nil, checked_out_at: now, updated_by_id: actor, session_starts_at: nil, session_ends_at: nil)
        when "edit_session"
          check!(row.persisted? && row.occupied?, "Ô chưa có người ngồi.")
          session_start = parse_datetime(params[:session_starts_at])
          session_end = parse_datetime(params[:session_ends_at])
          validate_session!(session_start, session_end)
          row.update!(session_starts_at: session_start, session_ends_at: session_end, updated_by_id: actor)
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
          check!(target == seat || !@tournament.seat_assignments.occupied.exists?(seat: target), "Ô đích đang có người ngồi.")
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
        check!(@tournament.status == "running", "Chỉ cân cá khi giải đang diễn ra.")
        check!(@tournament.weighings.count < 3000, "Giải đã đạt giới hạn 3.000 lượt cân.")
        seat = parse_number(params[:seat])
        grams = parse_kg(params[:weight_kg])
        check!(seat.between?(1, @tournament.capacity), "Ô câu không tồn tại.")
        check!(grams.between?(1, 1_000_000), "Trọng lượng phải từ 0,001 đến 1.000 kg.")
        species = params[:species].to_s.strip.presence || "Chưa ghi loại cá"
        check!(species.length <= 80, "Loại cá tối đa 80 ký tự.")
        weigh_note = params[:weigh_note].to_s.strip.presence
        check!(weigh_note.nil? || weigh_note.length <= 250, "Ghi chú tối đa 250 ký tự.")
        weighed_at = params[:weighed_at].present? ? parse_datetime(params[:weighed_at]) : Time.current
        check!(weighed_at <= Time.current + 60, "Giờ cân không thể ở tương lai.")
        check!(weighed_at >= @tournament.starts_at && weighed_at <= @tournament.ends_at, "Giờ cân phải trong thời gian tính giải.")
        note = qualification_note(@tournament, species, grams, weighed_at)
        photo = receive_photo(params[:photo_data])
        check!(!@tournament.photo_required || photo.present?, "Giải này yêu cầu ảnh xác nhận khi cân cá.")
        @tournament.weighings.create!(
          seat: seat, weight_grams: grams, species: species, weighed_at: weighed_at,
          qualified: note.nil?, qualification_note: note, photo_upload: photo, weigh_note: weigh_note,
          verified_by_id: current_user.id,
        )
      end
      success
    end

    def void_weighing
      with_visible_tournament_lock do
        check!(%w[running finished].include?(@tournament.status), "Chỉ đính chính khi giải đang thi đấu hoặc đã kết thúc.")
        r = @tournament.weighings.find_by(id: params[:weighing_id])
        raise Discourse::NotFound unless r
        check!(r.voided_at.nil?, "Lượt cân đã bị hủy.")
        reason = params[:reason].to_s.strip
        check!(reason.length.between?(3, 200), "Nhập lý do hủy (3–200 ký tự).")
        before = snapshot_weighing(r)
        r.update!(voided_at: Time.current, voided_by_id: current_user.id, void_reason: reason)
        log_change!(@tournament, "Hủy lượt cân ##{r.id}", before, snapshot_weighing(r), reason)
        reconcile_manual_awards!(@tournament)
      end
      success
    end

    def correct_weighing
      with_visible_tournament_lock do
        t = @tournament
        check!(%w[running finished].include?(t.status), "Chỉ đính chính trong hoặc sau giải.")
        r = t.weighings.find_by(id: params[:weighing_id])
        raise Discourse::NotFound unless r
        check!(r.voided_at.nil?, "Không sửa lượt cân đã hủy.")
        reason = correction_reason!
        before = snapshot_weighing(r)
        seat = parse_number(params[:seat])
        grams = parse_kg(params[:weight_kg])
        check!(seat.between?(1, t.capacity), "Ô câu không tồn tại.")
        check!(grams.between?(1, 1_000_000), "Trọng lượng không hợp lệ.")
        species = params[:species].to_s.strip.presence || "Chưa ghi loại cá"
        timestamp = params[:weighed_at] == datetime_local(r.weighed_at) ? r.weighed_at : parse_datetime(params[:weighed_at])
        check!(timestamp <= Time.current + 60, "Giờ cân không thể ở tương lai.")
        qualification = qualification_note(t, species, grams, timestamp)
        r.update!(seat: seat, weight_grams: grams, species: species, weighed_at: timestamp,
          weigh_note: params[:weigh_note].to_s.strip.presence, qualified: qualification.nil?, qualification_note: qualification)
        log_change!(t, "Đính chính lượt cân ##{r.id}", before, snapshot_weighing(r), reason)
        reconcile_manual_awards!(t)
      end
      success
    end

    def transition
      with_visible_tournament_lock do
        if params[:target] == "reopened"
          t = @tournament
          check!(t.status == "finished", "Chỉ mở lại giải đã kết thúc.")
          reason = correction_reason!
          before = { status: t.status, published_at: t.published_at&.iso8601, manual_award_results: t.manual_award_results }
          t.update!(status: "running", published_at: nil, manual_award_results: {})
          log_change!(t, "Mở lại giải thi đấu", before, { status: t.status, published_at: nil, manual_award_results: {} }, reason)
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
        check!(t.status == "finished", "Hãy kết thúc và chốt bảng xếp hạng trước khi xác nhận giải thủ công.")
        categories = AwardConfiguration.effective(t)
        category = categories.find { |c| c["key"] == params[:award_key] && AwardConfiguration.manual?(c) }
        check!(category.present?, "Không tìm thấy hạng mục thủ công.")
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
            used = [auto[:biggest]&.seat, auto[:smallest]&.seat, auto[:most]&.dig(:seat)].compact
            results.each { |key, row| used << row["seat"] if key != category["key"] }
            check!(!used.include?(seat), "Ô đã nhận một giải khác. Điều lệ mỗi ô chỉ nhận một giải.")
          end
          results[category["key"]] = { "seat" => seat, "recipient" => recipient, "note" => note,
            "confirmed_at" => Time.current.iso8601, "confirmed_by_id" => current_user.id }
        end
        before = t.manual_award_results.deep_dup
        t.update!(manual_award_results: results)
        log_change!(t, "Cập nhật giải thủ công", before, results)
      end
      success
    rescue ArgumentError => e
      raise RuleViolation, e.message
    end

    private

    def transition_live!(target)
      case target
      when "running"
        check!(@tournament.status == "open", "Giải đã được bắt đầu hoặc đã kết thúc.")
        @tournament.update!(status: "running", actual_started_at: Time.current)
      when "finished"
        check!(@tournament.status == "running", "Giải chưa bắt đầu.")
        @tournament.update!(status: "finished", published_at: Time.current)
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

    def qualification_note(t, species, grams, weighed_at = nil)
      return "Ngoài thời gian tính giải" if weighed_at && (weighed_at < t.starts_at || weighed_at > t.ends_at)
      if t.qualifying_species.present? && species.strip.downcase != t.qualifying_species.strip.downcase
        return "Không thuộc loại cá tính giải"
      end
      return "Chưa đạt trọng lượng tối thiểu" if grams < t.min_weight_grams
      nil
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
      return false unless current_user
      return true if current_user.admin?
      group = Group.find_by(name: SiteSetting.sorae_giai_dau_nhom_chu_ho)
      group.present? && GroupUser.exists?(group_id: group.id, user_id: current_user.id)
    end

    def manager?(t)
      current_user.present? && (current_user.admin? || (t.owner_id == current_user.id && can_create?))
    end

    def site_admin?
      current_user.present? && current_user.admin?
    end

    def with_visible_tournament_lock
      @tournament.with_lock do
        raise Discourse::NotFound if @tournament.deleted_at.present?
        yield
      end
    end

    # Never drop a numbered seat with recorded occupancy, a weigh-in, or a registered
    # participant. Schedule edits retain catches and recalculate time eligibility.
    def validate_schedule_changes!(attrs)
      t = @tournament
      schedule_changed = [:starts_at, :ends_at, :capacity].any? { |key| attrs.key?(key) && attrs[key] != t.public_send(key) }
      return unless schedule_changed
      if attrs.key?(:capacity) && attrs[:capacity] != t.capacity
        minimum = [
          t.manual_count, t.approved.count, t.registrations.maximum(:seat),
          t.seat_assignments.maximum(:seat), t.seat_events.maximum(:seat),
          t.seat_events.maximum(:target_seat), t.weighings.maximum(:seat),
          *t.manual_award_results.values.map { |r| r["seat"] },
        ].compact.max || 0
        check!(attrs[:capacity] >= minimum, "Không thể giảm số ô xuống dưới #{minimum} vì đã có dữ liệu đặt chỗ, nhận ô hoặc kết quả.")
      end
      if attrs.key?(:starts_at) || attrs.key?(:ends_at)
        starts_at = attrs.fetch(:starts_at, t.starts_at)
        ends_at = attrs.fetch(:ends_at, t.ends_at)
        check!(ends_at > starts_at, "Giờ kết thúc phải sau giờ bắt đầu.")

      end
    end

    def correction_reason!
      reason = params[:reason].to_s.strip
      check!(reason.length.between?(3, 200), "Nhập lý do đính chính (3–200 ký tự).")
      reason
    end

    def snapshot_event(t)
      t.attributes.slice("title", "pond_name", "address", "fishing_type", "fee_text", "fee_vnd", "capacity",
        "rules", "rules_blocks", "prizes", "award_categories", "award_biggest", "award_smallest",
        "seat_warning_minutes", "mode", "qualifying_species", "min_weight_grams", "one_award_per_seat", "photo_required")
        .merge("starts_at" => t.starts_at.iso8601, "ends_at" => t.ends_at.iso8601)
    end

    def snapshot_weighing(r)
      r.attributes.slice("seat", "weight_grams", "species", "weigh_note", "qualified", "qualification_note", "void_reason")
        .merge("weighed_at" => r.weighed_at.iso8601, "voided_at" => r.voided_at&.iso8601)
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
      return unless t.live? && %w[starts_at ends_at].any? { |key| before[key] != after[key] }
      changed = 0
      t.weighings.find_each do |r|
        note = qualification_note(t, r.species, r.weight_grams, r.weighed_at)
        next if r.qualified == note.nil? && r.qualification_note == note
        r.update!(qualified: note.nil?, qualification_note: note)
        changed += 1
      end
      log_change!(t, "Tính lại điều kiện theo thời gian", { affected: 0 }, { affected: changed }) if changed > 0
      reconcile_manual_awards!(t)
    end

    def reconcile_manual_awards!(t)
      return if !t.live? || !t.one_award_per_seat || t.manual_award_results.blank?
      auto = automatic_awards(t, AwardConfiguration.effective(t))
      used = [auto[:biggest]&.seat, auto[:smallest]&.seat, auto[:most]&.dig(:seat)].compact
      before = t.manual_award_results.deep_dup
      remaining = before.reject { |_key, result| used.include?(result["seat"]) }
      return if remaining == before
      t.update!(manual_award_results: remaining)
      log_change!(t, "Gỡ giải thủ công bị trùng ô", before, remaining, "Bảng xếp hạng tự động đã thay đổi; cần xác nhận lại.")
    end

    AUDIT_LABELS = {
      "title" => "Tên giải", "pond_name" => "Tên hồ", "address" => "Địa chỉ",
      "starts_at" => "Bắt đầu", "ends_at" => "Kết thúc", "capacity" => "Tổng số ô",
      "seat" => "Ô câu", "weight_grams" => "Trọng lượng (g)", "fish_count" => "Số cá",
      "species" => "Loại cá", "weighed_at" => "Giờ cân", "weigh_note" => "Ghi chú",
      "qualified" => "Đủ điều kiện", "qualification_note" => "Lý do không tính",
      "voided_at" => "Giờ hủy lượt cân", "void_reason" => "Lý do hủy",
      "rules" => "Điều lệ", "rules_blocks" => "Định dạng và ảnh điều lệ",
      "fee_text" => "Giá ca câu", "prizes" => "Giải thưởng", "award_categories" => "Hạng mục",
      "published_at" => "Giờ công bố", "status" => "Trạng thái", "affected" => "Số lượt thay đổi",
      "manual_award_results" => "Kết quả giải thủ công", "deleted_at" => "Giờ xóa",
    }.freeze

    def audit_value(value)
      case value
      when nil then "—"
      when true then "Có"
      when false then "Không"
      when Hash, Array then value.to_json.truncate(300)
      else value.to_s.truncate(400)
      end
    end

    def change_log_detail(t)
      t.change_logs.includes(:actor).order(id: :desc).limit(50).map do |log|
        changes = (log.before_data.keys | log.after_data.keys).map do |key|
          { label: AUDIT_LABELS.fetch(key, key), before: audit_value(log.before_data[key]), after: audit_value(log.after_data[key]) }
        end
        { id: log.id, action: log.action, reason: log.reason, actor: log.actor&.username || "Tài khoản đã xóa",
          time: datetime_display(log.created_at), changes: changes }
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
        if t.rules_blocks.present? && t.saved_change_to_rules?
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
      t.update!(rules: plain, rules_blocks: normalized)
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
        :fee_vnd, :fee_text, :capacity, :rules, :prizes, :mode,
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
      attrs[:min_weight_grams] = parse_kg(p[:min_weight_kg].presence || "0")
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
      if attrs[:mode] != "live"
        attrs[:award_categories] = nil
        attrs[:manual_award_results] = {}
      end
      attrs.delete(:award_categories_json)
      attrs
    end

    def parse_award_config(raw)
      AwardConfiguration.parse(raw)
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
      kinds = categories.map { |c| c["kind"] }
      used = []
      biggest = kinds.include?("biggest") ? eligible.order(weight_grams: :desc, weighed_at: :asc, id: :asc).includes(:photo_upload).first : nil
      used << biggest.seat if biggest && t.one_award_per_seat
      small_scope = used.empty? ? eligible : eligible.where.not(seat: used)
      smallest = kinds.include?("smallest") ? small_scope.order(weight_grams: :asc, weighed_at: :asc, id: :asc).includes(:photo_upload).first : nil
      used << smallest.seat if smallest && t.one_award_per_seat
      # On count ties, the seat that reached that final count earlier wins; then lower seat number.
      counts = if kinds.include?("most")
        eligible.group(:seat).order(Arel.sql("COUNT(*) DESC, MAX(weighed_at) ASC, seat ASC"))
          .pluck(:seat, Arel.sql("COUNT(*)")).each_with_index.map { |(seat, count), i| { seat: seat.to_i, fish_count: count.to_i, rank: i + 1 } }
      else
        []
      end
      most = counts.find { |row| !used.include?(row[:seat]) }
      { biggest: biggest, smallest: smallest, most: most, count_ranking: counts }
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

    def summary(t, count = nil)
      count = t.live? ? t.manual_count : (count || t.approved.count)
      {
        id: t.id, title: t.title, pond_name: t.pond_name, address: t.address,
        public_path: tournament_path(t), can_delete: manager?(t),
        fishing_type: t.fishing_type, owner: t.owner&.username || "Tài khoản đã xóa",
        starts_at: datetime_local(t.starts_at), ends_at: datetime_local(t.ends_at),
        starts_label: datetime_display(t.starts_at), ends_label: datetime_display(t.ends_at),
        fee_vnd: t.fee_vnd, fee_text: t.fee_text, capacity: t.capacity, approved_count: count,
        mode: t.mode, available_count: [t.capacity - count, 0].max,
        ends_at_iso: t.ends_at.iso8601, starts_at_iso: t.starts_at.iso8601,
        status: t.status, status_label: (t.live? && t.status == "open" ? "Đang nhận đặt ô" : STATUS_TEXT.fetch(t.status)),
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
      manage = manager?(t)
      return live_detail(t, manage) if t.live?
      own = current_user && t.registrations.find_by(user_id: current_user.id)
      data = summary(t).merge(
        rules: t.rules, rules_blocks: rules_detail(t), change_logs: manage ? change_log_detail(t) : [], prizes: t.prizes, can_manage: manage, logged_in: current_user.present?,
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
      categories = AwardConfiguration.effective(t)
      kinds = categories.map { |c| c["kind"] }
      direction = kinds.include?("smallest") && !kinds.include?("biggest") ? :asc : :desc
      best = eligible.select("DISTINCT ON (seat) sorae_tournament_weighings.*")
        .order(:seat, weight_grams: direction, weighed_at: :asc, id: :asc)
        .includes(:photo_upload).to_a
        .sort_by { |r| [direction == :asc ? r.weight_grams : -r.weight_grams, r.weighed_at, r.id] }
      automatic = automatic_awards(t, categories, eligible)
      biggest = automatic[:biggest]
      smallest = automatic[:smallest]
      most = automatic[:most]
      count_ranking = automatic[:count_ranking]
      count_by_seat = count_ranking.index_by { |r| r[:seat] }
      manual_results = t.manual_award_results || {}
      prize_images = t.media_items.where(kind: "prize_photo").includes(:upload).index_by(&:award_key)
      awards = categories.map do |category|
        result = case category["kind"]
        when "biggest" then biggest && weighing_row(biggest)
        when "smallest" then smallest && weighing_row(smallest)
        when "most" then most
        else
          value = manual_results[category["key"]]
          value && value.except("confirmed_by_id")
        end
        media = prize_images[category["key"]]
        prize_photo = media && media.upload && !media.upload.secure? ? { id: media.id, url: Discourse.store.cdn_url(media.upload.url) } : nil
        category.merge("manual" => AwardConfiguration.manual?(category), "result" => result, "prize_photo" => prize_photo)
      end
      seat_counts = valid.group(:seat).count
      best_by_seat = best.index_by(&:seat)
      occupied = t.seat_assignments.occupied.index_by(&:seat)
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
      last_entry = valid.order(id: :desc).first
      summary(t).merge(
        rules: t.rules, rules_blocks: rules_detail(t), change_logs: manage ? change_log_detail(t) : [], prizes: t.prizes, can_manage: manage, can_edit: manage,
        can_edit_full: manage && t.status == "open" && !t.weighings.exists? && !t.registrations.exists?,
        can_edit_schedule: manage && t.schedule_editable?,
        seat_warning_minutes: t.seat_warning_minutes,
        manual_count: t.manual_count, occupied_count: occupied.size, vacant_count: t.capacity - occupied.size, award_mode: t.award_mode,
        award_biggest: t.award_biggest, award_smallest: t.award_smallest,
        award_categories: categories, awards: awards,
        show_biggest: kinds.include?("biggest"), show_smallest: kinds.include?("smallest"),
        show_most: kinds.include?("most"), ranking_smallest: direction == :asc,
        most: most, count_ranking: count_ranking,
        qualifying_species: t.qualifying_species, min_weight_kg: (t.min_weight_grams / 1000.0).to_s,
        one_award_per_seat: t.one_award_per_seat, photo_required: t.photo_required,
        actual_started_at: t.actual_started_at && datetime_display(t.actual_started_at),
        finished_at: t.published_at && datetime_display(t.published_at),
        server_now: Time.current.iso8601, weigh_count: seat_counts.values.sum, fish_count: seat_counts.values.sum,
        eligible_count: eligible.count, caught_seat_count: seat_counts.size,
        latest_id: last_entry&.id, latest_seat: last_entry&.seat,
        biggest: biggest && weighing_row(biggest),
        smallest: smallest && weighing_row(smallest),
        ranking: best.each_with_index.map { |r, i| weighing_row(r).merge(rank: i + 1) },
        seats: (1..t.capacity).map do |n|
          person = occupied[n]
          photo = photo_by_seat[n]&.photo_upload
          {
            number: n, count: seat_counts.fetch(n, 0),
            occupied: person.present?, angler_label: person&.angler_label,
            session_starts_at: manage && person&.session_starts_at ? datetime_local(person.session_starts_at) : nil,
            session_ends_at: manage && person&.session_ends_at ? datetime_local(person.session_ends_at) : nil,
            session_ends_iso: manage && person&.session_ends_at ? person.session_ends_at.iso8601 : nil,
            session_starts_iso: manage && person&.session_starts_at ? person.session_starts_at.iso8601 : nil,
            weight_grams: best_by_seat[n]&.weight_grams,
            top_rank: top_ranks[n],
            eligible_fish_count: count_by_seat[n]&.dig(:fish_count),
            most_winner: most&.dig(:seat) == n,
            manual_awards: awards.filter_map { |award| award["title"] if award["manual"] && award["result"]&.dig("seat") == n },
            min_weight_grams: smallest&.seat == n ? smallest.weight_grams : nil,
            photo_url: photo && !photo.secure? ? Discourse.store.cdn_url(photo.url) : nil,
          }
        end,
        history: history.includes(:photo_upload).order(weighed_at: :desc, id: :desc).limit(50).map { |r| weighing_row(r) },
        seat_events: manage ? t.seat_events.order(created_at: :desc, id: :desc).limit(20).map { |e|
          { action: e.action, seat: e.seat, target_seat: e.target_seat, angler_label: e.angler_label, time_label: datetime_display(e.created_at),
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
