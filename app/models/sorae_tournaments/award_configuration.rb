# frozen_string_literal: true

require "json"
module ::SoraeTournaments
  class AwardConfiguration
    AUTOMATIC = {
      "biggest" => "Cá to nhất",
      "smallest" => "Cá nhỏ nhất",
      "most" => "Nhiều cá nhất",
    }.freeze
    MANUAL = %w[encouragement custom].freeze
    KINDS = (AUTOMATIC.keys + MANUAL).freeze
    MAX_CATEGORIES = 20

    def self.effective(tournament)
      return tournament.award_categories if tournament.award_categories.present?

      rows = []
      if tournament.award_mode != "smallest"
        rows << { "key" => "biggest", "kind" => "biggest", "title" => AUTOMATIC["biggest"], "prize" => tournament.award_biggest.to_s, "criteria" => "" }
      end
      if tournament.award_mode != "biggest"
        rows << { "key" => "smallest", "kind" => "smallest", "title" => AUTOMATIC["smallest"], "prize" => tournament.award_smallest.to_s, "criteria" => "" }
      end
      rows
    end

    # Returns normalized string-keyed records, with bounded fields and stable unique keys.
    def self.parse(raw)
      raise ArgumentError, "Dữ liệu hạng mục không hợp lệ." unless raw.is_a?(String) && raw.bytesize <= 100_000
      items = JSON.parse(raw)
      unless items.is_a?(Array) && items.length.between?(1, MAX_CATEGORIES)
        raise ArgumentError, "Chọn từ 1 đến #{MAX_CATEGORIES} hạng mục."
      end
      keys = []
      auto = []
      items.map do |item|
        raise ArgumentError, "Hạng mục không hợp lệ." unless item.is_a?(Hash)
        key = item["key"]
        kind = item["kind"]
        unless key.is_a?(String) && /\A[a-z0-9_-]{1,50}\z/.match?(key) && !keys.include?(key) && KINDS.include?(kind)
          raise ArgumentError, "Mã hạng mục trùng hoặc không hợp lệ."
        end
        keys << key
        if AUTOMATIC.key?(kind)
          raise ArgumentError, "Mỗi hạng mục tự động chỉ được chọn một lần." if auto.include?(kind)
          auto << kind
        end
        title = AUTOMATIC[kind] || field(item["title"], 100)
        raise ArgumentError, "Hãy nhập tên giải thủ công." if title.blank?
        { "key" => key, "kind" => kind, "title" => title, "prize" => field(item["prize"], 250),
          "criteria" => field(item["criteria"], 500) }
      end
    rescue JSON::ParserError
      raise ArgumentError, "Dữ liệu hạng mục không hợp lệ."
    end

    def self.field(value, max)
      value = "" if value.nil?
      raise ArgumentError, "Nội dung hạng mục không hợp lệ." unless value.is_a?(String)
      value = value.strip
      raise ArgumentError, "Nội dung hạng mục vượt quá #{max} ký tự." if value.length > max
      value
    end

    def self.manual?(category)
      MANUAL.include?(category["kind"])
    end
  end
end
