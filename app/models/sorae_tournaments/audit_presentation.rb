# frozen_string_literal: true

require "json"
require "time"
module ::SoraeTournaments
  # Presentation only. Raw before_data/after_data, permissions and dedup keys stay intact.
  class AuditPresentation
    LABELS = {
      "max_weight_grams" => "Cân tối đa", "strict_min" => "Phải lớn hơn ngưỡng cân", "species_points" => "Điểm theo loài", "species_counts" => "Số cá từng loài", "score" => "Điểm",
      "review_status" => "Trạng thái xét cá", "review_reason" => "Lý do xét cá", "reviewed_at" => "Giờ xét cá", "excluded_seats" => "Ô không thi đấu", "attendance" => "Kiểm phiếu", "payment_status" => "Trạng thái ghi thu", "sessions" => "Số ca", "deposit" => "Cọc đã ghi", "count" => "Số suất",
      "title" => "Tên", "pond_name" => "Tên hồ", "address" => "Địa chỉ", "fishing_type" => "Hình thức câu",
      "starts_at" => "Bắt đầu", "ends_at" => "Kết thúc", "stopped_at" => "Dừng thi đấu", "caught_at" => "Giờ lên cá",
      "capacity" => "Tổng số ô", "seat" => "Ô câu", "weight_grams" => "Trọng lượng", "fish_count" => "Số cá",
      "species" => "Loại cá", "weighed_at" => "Giờ cân", "weigh_note" => "Ghi chú cá",
      "qualified" => "Đủ điều kiện", "qualification_note" => "Lý do không tính",
      "voided_at" => "Giờ hủy cá", "void_reason" => "Lý do hủy", "voided" => "Đã hủy",
      "rules" => "Điều lệ", "rules_blocks" => "Nội dung điều lệ", "rules_markdown" => "Định dạng điều lệ",
      "fee_text" => "Giá ca câu", "prizes" => "Giải thưởng", "prizes_markdown" => "Định dạng giải thưởng",
      "published_at" => "Giờ công bố", "status" => "Trạng thái", "affected" => "Số lượt thay đổi",
      "deleted_at" => "Giờ lưu vào thùng rác", "label" => "Tên khoản thu", "fee_vnd" => "Phải thu",
      "deposit_vnd" => "Đã cọc", "paid_vnd" => "Đã thu", "note" => "Ghi chú",
      "prize" => "Phần thưởng", "criteria" => "Tiêu chí", "kind" => "Hình thức", "priority" => "Ưu tiên",
      "species_scope" => "Phạm vi loại cá", "qualifying_species" => "Loại cá tính giải",
      "min_weight_grams" => "Ngưỡng cân", "target_grams" => "Trọng lượng mục tiêu",
      "tie_break" => "Khi bằng nhau", "decision_mode" => "Cách xác nhận", "award_biggest" => "Thưởng cá lớn",
      "award_smallest" => "Thưởng cá nhỏ", "one_award_per_seat" => "Mỗi ô chỉ nhận một giải",
      "photo_required" => "Bắt buộc ảnh cân", "photo_upload_id" => "Ảnh minh chứng",
      "seat_warning_minutes" => "Báo sắp hết ca (phút)", "mode" => "Chế độ", "recording_mode" => "Cách báo cá",
      "catch_confirmed_from" => "Cá lên từ", "catch_confirmed_until" => "Cá lên đến",
      "approved" => "Đã duyệt", "recipient" => "Người nhận", "confirmed_at" => "Giờ xác nhận", "owner_adjusted" => "Chủ hồ điều chỉnh",
      "catch_time_confirmed" => "Xác nhận đúng giờ", "delivered" => "Đã trao", "delivered_at" => "Giờ trao",
      "cancelled" => "Đã hủy", "cancel_reason" => "Lý do hủy", "sponsor" => "Nhà tài trợ", "value" => "Giá trị quà",
      "stock" => "Tổng phần quà", "stock_delta" => "Số quà bổ sung", "public_value" => "Công khai giá trị quà",
      "username" => "Tài khoản", "residual_grams" => "Cân chưa phân bổ", "time_label" => "Thời gian cân",
      "manual_count" => "Số ô đã đặt", "operation" => "Thao tác", "fish_per_gift" => "Số cá đổi quà",
      "seat_limit" => "Giới hạn quà mỗi lượt câu", "manual" => "Duyệt thủ công", "stackable" => "Cho nhận đồng thời",
      "gift_id" => "Chương trình quà", "reward" => "Tên quà", "total" => "Tổng phần quà của lượt", "delta" => "Điều chỉnh số phần", "seats" => "Các ô", "from" => "Áp dụng từ", "recurrence_days" => "Ngày lặp", "recurrence_auto" => "Tự động tạo giải",
    }.freeze
    VISIBILITY_LABELS = {
      "identity" => "Thông tin giải/hồ", "location" => "Địa điểm", "schedule" => "Lịch thi đấu", "capacity" => "Số ô",
      "booked" => "Ô đã đặt", "available" => "Ô còn trống", "seats" => "Sơ đồ ô", "names" => "Tên cần thủ",
      "sessions" => "Thời gian ca", "fish_count" => "Số cá", "total_weight" => "Tổng cân", "ranking" => "Xếp hạng",
      "history" => "Nhật ký cá", "photos" => "Ảnh", "awards" => "Giải thưởng", "gifts" => "Quà",
      "gift_stock" => "Số quà", "gift_history" => "Nhật ký quà", "rules" => "Điều lệ",
    }.freeze
    VALUES = {
      "review_status" => { "automatic" => "Theo thể lệ", "valid" => "Đã xác nhận", "pending" => "Chờ xét", "invalid" => "Không hợp lệ" },
      "attendance" => { "waiting" => "Chưa đến", "arrived" => "Đã đến", "absent" => "Vắng mặt" },
      "payment_status" => { "unpaid" => "Chưa ghi thu", "deposit" => "Đã ghi cọc", "paid" => "Đã ghi đủ" },
      "status" => { "open" => "Đang nhận đặt ô", "closed" => "Đã đóng đăng ký", "running" => "Đang thi đấu", "settling" => "Đang tổng kết", "finished" => "Đã công bố", "cancelled" => "Đã hủy", "approved" => "Đã duyệt", "pending" => "Chờ duyệt", "rejected" => "Từ chối", "withdrawn" => "Đã rút" },
      "mode" => { "public" => "Công khai", "link" => "Ai có liên kết", "private" => "Riêng tư", "live" => "Trực tiếp", "registered" => "Đăng ký", "registration" => "Đăng ký" },
      "recording_mode" => { "count" => "Chỉ đếm cá", "weight" => "Cân từng con", "flexible" => "Báo cá có/không cân" },
      "kind" => AwardConfiguration::AUTOMATIC.merge("custom" => "Tùy chỉnh", "encouragement" => "Khuyến khích", "pending" => "Chờ xác định", "cash" => "Tiền mặt", "gift" => "Quà", "secret" => "Bí mật"),
      "species_scope" => { "all" => "Mọi loại cá", "common" => "Theo điều kiện chung", "specific" => "Loại cá riêng" },
      "tie_break" => { "earliest" => "Cá lên sớm hơn", "latest" => "Cá lên muộn hơn" },
      "decision_mode" => { "automatic" => "Tự động", "manual" => "Chủ hồ xác nhận" },
      "operation" => { "pause" => "Tạm dừng", "resume" => "Tiếp tục", "stop" => "Dừng", "add_stock" => "Bổ sung quà", "stock" => "Bổ sung quà", "edit" => "Chỉnh sửa", "deliver_all" => "Trao tất cả", "approve_batch" => "Duyệt các phần đã chọn", "deliver_batch" => "Trao các phần đã chọn", "adjust" => "Điều chỉnh số lượng", "deliver" => "Trao quà", "cancel" => "Hủy", "approve" => "Duyệt", "remove_photo" => "Gỡ ảnh", "photo" => "Cập nhật ảnh" },
    }.freeze
    RESULT_FIELDS = %w[seat weight_grams fish_count score species_counts species recipient note caught_at weighed_at confirmed_at owner_adjusted catch_time_confirmed].freeze
    RESULT_ACTIONS = ["Cập nhật giải thủ công", "Gỡ giải thủ công bị trùng ô", "Xác nhận / sửa kết quả hạng mục", "Chốt kết quả tự động"].freeze

    def initialize(categories, gift_titles = {})
      @award_titles = categories.to_h { |row| [row["key"], row["title"]] }
      @gift_titles = gift_titles.transform_keys(&:to_s)
    end

    def entry(log, time)
      before = log.before_data || {}
      after = log.after_data || {}
      action = log.action.to_s
      # Internal IDs/UUIDs in old action strings are not useful to the operator.
      title = action.sub(/\s+#(?:[a-f0-9-]{8,}|\d+)\z/i, "")
      if action.start_with?("Đính chính lượt cân") && (seat = after["corrected_seat"] || after["seat"] || before["seat"])
        title = "Đính chính lượt cân ô #{seat}"
      end
      if action.match?(/quà #\d+\z/i) && (gift_title = @gift_titles[action[/\d+\z/]])
        title = "#{title}: #{gift_title}"
      end
      changes = if RESULT_ACTIONS.include?(action)
        result_diff(before, after, @award_titles)
      elsif action == "Sửa tiêu chí nhiều cá nhất"
        title = "Sửa tiêu chí: #{after["title"].presence || before["title"].presence || "Nhiều cá nhất"}"
        scalar_diff(before, after)
      else
        event_diff(before, after)
      end
      { id: log.id, action: title, reason: log.reason, actor: log.actor&.username || "Tài khoản đã xóa",
        time: time, changes: changes }
    end

    def event_diff(before, after)
      titles = @award_titles.merge((award_rows(before["award_categories"]) + award_rows(after["award_categories"])).to_h { |r| [r["key"], r["title"]] })
      (before.keys | after.keys).flat_map do |key|
        old, new_value = before[key], after[key]
        next [] if old == new_value
        case key
        when "award_categories"
          award_diff(old, new_value)
        when "manual_award_results", "confirmed_auto_awards"
          result_diff(hash(old), hash(new_value), titles)
        when "fields"
          scalar_diff(hash(old), hash(new_value), labels: VISIBILITY_LABELS, prefix: "Hiển thị")
        when "signature", "delivered_by_id", "delivered_snapshot"
          []
        when "pause_windows"
          [message("Khoảng tạm dừng đã được cập nhật")]
        else
          change = scalar(key, old, new_value)
          change ? [change] : []
        end
      end
    end

    def award_rows(value)
      value = JSON.parse(value) if value.is_a?(String)
      value.is_a?(Array) ? value.select { |r| r.is_a?(Hash) && r["key"].present? } : []
    rescue JSON::ParserError
      []
    end

    def award_diff(old, new_value)
      previous, current = [old, new_value].map { |value| award_rows(value).index_by { |r| r["key"] } }
      changes = (previous.keys | current.keys).flat_map do |key|
        a, b = previous[key], current[key]
        title = (b || a)["title"].presence || "Hạng mục"
        if !a
          [message("Thêm hạng mục: #{title}", award_summary(b))]
        elsif !b
          [message("Bỏ hạng mục: #{title}", award_summary(a))]
        else
          scalar_diff(a, b, prefix: title)
        end
      end
      if previous.keys.sort == current.keys.sort && previous.keys != current.keys
        changes << message("Đổi thứ tự hạng mục", current.values.map { |r| r["title"].presence || "Hạng mục" }.join(" · "))
      end
      changes
    end

    def award_summary(row)
      %w[kind prize species species_scope min_weight_grams max_weight_grams strict_min species_points target_grams priority tie_break decision_mode criteria].filter_map do |key|
        next if row[key].blank? && row[key] != 0
        "#{LABELS[key]}: #{value(key, row[key])}"
      end.join(" · ")
    end

    def result_diff(before, after, titles)
      (before.keys | after.keys).flat_map do |key|
        a, b = before[key], after[key]
        next [] if a == b
        title = titles[key].presence || VALUES["kind"][key] || "Hạng mục giải"
        if !b
          [message("Gỡ kết quả: #{title}", result_summary(a))]
        elsif !a
          [message("Xác nhận kết quả: #{title}", result_summary(b))]
        else
          changes = scalar_diff(result_fields(a), result_fields(b), prefix: title)
          changes.empty? ? [message("Cập nhật xác nhận: #{title}", result_summary(b))] : changes
        end
      end
    end

    def result_fields(row)
      fields = hash(row)
      # An automatic award snapshot wraps its actual result and confirmation time.
      if fields.key?("result")
        hash(fields["result"]).merge("confirmed_at" => fields["confirmed_at"])
      else
        fields
      end.slice(*RESULT_FIELDS)
    end

    def result_summary(row)
      fields = result_fields(row)
      return "Chưa có ô đủ điều kiện" if fields["seat"].nil?
      RESULT_FIELDS.filter_map { |key| "#{LABELS[key]}: #{value(key, fields[key])}" if fields[key].present? }.join(" · ")
    end

    def hash(value)
      value.is_a?(Hash) ? value : {}
    end

    def scalar_diff(a, b, labels: LABELS, prefix: nil)
      (a.keys | b.keys).filter_map { |key| scalar(key, a[key], b[key], labels: labels, prefix: prefix) unless a[key] == b[key] }
    end

    def scalar(key, old, new_value, labels: LABELS, prefix: nil)
      label = labels[key]
      return unless label # Never show unknown keys, internal IDs, request keys or tokens.
      label = "#{prefix} – #{label}" if prefix.present?
      if key == "photo_upload_id"
        return message(label, old.present? ? (new_value.present? ? "Đã thay ảnh" : "Đã gỡ ảnh") : "Đã thêm ảnh")
      end
      if key == "recurrence_days"
        days = %w[CN T2 T3 T4 T5 T6 T7]
        label_days = ->(raw) { Array(raw).filter_map { |day| days[day.to_i] if day.to_s.match?(/\A[0-6]\z/) }.join(", ").presence || "Không lặp" }
        return { label: label, before: label_days.call(old), after: label_days.call(new_value), has_before: !old.nil?, has_after: !new_value.nil? }
      end
      if key == "rules_blocks"
        return message(label, "Đã cập nhật nội dung và định dạng")
      end
      if old.is_a?(Hash) || old.is_a?(Array) || new_value.is_a?(Hash) || new_value.is_a?(Array)
        return message(label, "Đã cập nhật")
      end
      { label: label, before: value(key, old), after: value(key, new_value), has_before: !old.nil?, has_after: !new_value.nil? }
    end

    def message(label, detail = nil)
      { label: label, detail: detail }
    end

    def value(key, raw)
      return "Chưa ghi" if raw.nil?
      return raw ? "Có" : "Không" if raw == true || raw == false
      if key.end_with?("_grams") && raw.to_s.match?(/\A\d+\z/)
        num = raw.to_i
        return "#{num / 1000}#{num % 1000 == 0 ? "" : "," + format("%03d", num % 1000).sub(/0+\z/, "")} kg"
      end
      if (key.end_with?("_vnd") || %w[prize award_biggest award_smallest].include?(key)) && raw.to_s.match?(/\A\d+\z/)
        return "#{raw.to_s.reverse.scan(/.{1,3}/).join(".").reverse} đ"
      end
      if key == "gift_id"
        return @gift_titles[raw.to_s] || "Chương trình quà"
      end
      if key.end_with?("_at") || key == "from" || %w[catch_confirmed_from catch_confirmed_until].include?(key)
        stamp = Time.zone.parse(raw.to_s)
        return stamp.in_time_zone("Asia/Ho_Chi_Minh").strftime("%d/%m/%Y · %H:%M") if stamp
        return "Thời gian đã ghi nhận"
      end
      return VALUES[key][raw.to_s] || "Đã cập nhật" if VALUES.key?(key)
      raw.to_s.presence&.truncate(400) || "Chưa ghi"
    rescue ArgumentError, TypeError
      "Đã cập nhật"
    end
  end
end
