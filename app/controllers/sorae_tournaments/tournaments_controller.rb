# frozen_string_literal: true

module ::SoraeTournaments
  class TournamentsController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    requires_login except: [:index, :show]
    before_action :load_tournament, except: [:index, :create]
    before_action :require_manager, only: [:update, :decision, :result, :transition, :draw]
    before_action :require_active_user, except: [:index, :show]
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
      scope = Tournament.includes(:owner).order(created_at: :desc, id: :desc)
      items = scope.offset((page - 1) * 30).limit(31).to_a
      counts = Registration.where(tournament_id: items.map(&:id), status: "approved").group(:tournament_id).count
      render json: {
        items: items.first(30).map { |t| summary(t, counts.fetch(t.id, 0)) },
        can_create: can_create?,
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
      t = Tournament.create!(tournament_params.merge(owner_id: current_user.id, status: "open"))
      render json: { id: t.id }, status: :created
    end

    def update
      @tournament.with_lock do
        check!(@tournament.status == "open", "Chỉ sửa giải khi đang mở đăng ký.")
        # Prevent changing advertised rules, dates, fee, etc. after the first application.
        check!(!@tournament.registrations.exists?, "Đã có người đăng ký. Không được thay đổi điều lệ hoặc thông tin giải.")
        @tournament.update!(tournament_params)
      end
      success
    end

    def register
      @tournament.with_lock do
        check!(@tournament.registration_open?, "Giải đã ngừng nhận đăng ký.")
        r = @tournament.registrations.find_or_initialize_by(user_id: current_user.id)
        check!(r.new_record? || r.status == "withdrawn", "Bạn đã đăng ký hoặc đã được xử lý.")
        r.assign_attributes(status: "pending", seat: nil, weight_grams: nil, fish_count: nil)
        r.save!
      end
      success
    end

    def withdraw
      @tournament.with_lock do
        check!(@tournament.status == "open", "Đã chốt danh sách. Vui lòng liên hệ chủ giải.")
        r = @tournament.registrations.find_by(user_id: current_user.id)
        check!(r && %w[pending approved].include?(r.status), "Không có đăng ký để hủy.")
        r.update!(status: "withdrawn")
      end
      success
    end

    def decision
      @tournament.with_lock do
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
      @tournament.with_lock do
        check!(@tournament.status == "closed" && !@tournament.drawn_at, "Chỉ bốc thăm một lần sau khi chốt danh sách.")
        participants = @tournament.approved.to_a.shuffle(random: Random.new(Random.new_seed))
        check!(participants.any?, "Chưa có cần thủ được xác nhận.")
        participants.each_with_index { |r, i| r.update!(seat: i + 1) }
        @tournament.update!(drawn_at: Time.current)
      end
      success
    end

    def result
      @tournament.with_lock do
        check!(@tournament.status == "running", "Chỉ nhập điểm khi đang thi đấu.")
        r = registration
        check!(r.status == "approved", "Cần thủ chưa được xác nhận.")
        r.update!(weight_grams: parse_number(params[:weight_grams]), fish_count: parse_number(params[:fish_count]))
      end
      success
    end

    def transition
      @tournament.with_lock do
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
      success
    end

    private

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

    def require_manager
      raise Discourse::InvalidAccess unless manager?(@tournament)
    end

    def load_tournament
      @tournament = Tournament.find_by(id: params[:id])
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

    def tournament_params
      p = params.require(:tournament).permit(:title, :pond_name, :address, :fishing_type, :starts_at, :ends_at, :fee_vnd, :capacity, :rules, :prizes)
      attrs = p.to_h.symbolize_keys
      attrs[:starts_at] = parse_datetime(p[:starts_at])
      attrs[:ends_at] = parse_datetime(p[:ends_at])
      attrs[:fee_vnd] = parse_number(p[:fee_vnd])
      attrs[:capacity] = parse_number(p[:capacity])
      attrs
    end

    def datetime_local(value)
      value.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    end

    def datetime_display(value)
      value.in_time_zone("Asia/Ho_Chi_Minh").strftime("%d/%m/%Y · %H:%M")
    end

    def summary(t, count = t.approved.count)
      {
        id: t.id, title: t.title, pond_name: t.pond_name, address: t.address,
        fishing_type: t.fishing_type, owner: t.owner&.username || "Tài khoản đã xóa",
        starts_at: datetime_local(t.starts_at), ends_at: datetime_local(t.ends_at),
        starts_label: datetime_display(t.starts_at), ends_label: datetime_display(t.ends_at),
        fee_vnd: t.fee_vnd, capacity: t.capacity, approved_count: count,
        status: t.status, status_label: STATUS_TEXT.fetch(t.status),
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

    def detail(t)
      manage = manager?(t)
      own = current_user && t.registrations.find_by(user_id: current_user.id)
      data = summary(t).merge(
        rules: t.rules, prizes: t.prizes, can_manage: manage, logged_in: current_user.present?,
        own_registration: own && row(own), registration_open: t.registration_open?,
        drawn: t.drawn_at.present?,
        can_edit: manage && t.status == "open" && !t.registrations.exists?,
        participants: t.drawn_at ? t.approved.includes(:user).order(:seat).map { |r| row(r) } : [],
        results: t.status == "finished" ? ranked(t) : [],
      )
      if manage
        data[:registrations] = t.registrations.includes(:user).order(:id).map { |r| row(r, include_score: true) }
      end
      data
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
