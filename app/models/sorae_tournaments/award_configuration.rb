# frozen_string_literal: true

require "json"
module ::SoraeTournaments
  class AwardConfiguration
    AUTOMATIC = {
      "biggest" => "Cá to nhất",
      "smallest" => "Cá nhỏ nhất",
      "most" => "Nhiều cá nhất",
      "total" => "Tổng trọng lượng lớn nhất",
      "first" => "Cá lên đầu tiên",
      "last" => "Cá lên cuối cùng",
      "nearest" => "Cá gần trọng lượng quy định",
    }.freeze
    MANUAL = %w[encouragement custom].freeze
    MANUAL_CONFIRM = %w[total first last].freeze
    KINDS = (AUTOMATIC.keys + MANUAL).freeze
    MAX_CATEGORIES = 20

    def self.effective(tournament)
      if tournament.award_categories.present?
        return tournament.award_categories.map do |row|
          normalized = normalize(row)
          if MANUAL_CONFIRM.include?(row["kind"])
            normalized["decision_mode"] = row["decision_mode"] || (tournament.status == "finished" ? "automatic" : "manual")
          end
          normalized
        end
      end

      rows = []
      if tournament.award_mode != "smallest"
        rows << { "key" => "biggest", "kind" => "biggest", "title" => AUTOMATIC["biggest"], "prize" => tournament.award_biggest.to_s, "criteria" => "" }
      end
      if tournament.award_mode != "biggest"
        rows << { "key" => "smallest", "kind" => "smallest", "title" => AUTOMATIC["smallest"], "prize" => tournament.award_smallest.to_s, "criteria" => "" }
      end
      rows.map { |row| normalize(row) }
    end

    def self.normalize(row)
      normalized = row.merge("species" => row["species"].to_s, "target_grams" => row["target_grams"],
        "min_weight_grams" => row["min_weight_grams"], "priority" => row["priority"], "tie_break" => row["tie_break"] || "earliest")
      normalized["species_scope"] = row["species_scope"] || "common" if row["kind"] == "most"
      normalized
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
        species = AUTOMATIC.key?(kind) ? field(item["species"], 80) : ""
        scope = kind == "most" ? (item["species_scope"] || (species.present? ? "common" : "all")) : nil
        if scope
          raise ArgumentError, "Phạm vi loại cá không hợp lệ." unless %w[all common specific].include?(scope)
          species = "" if scope == "all"
          raise ArgumentError, "Nhập loại cá tính đầu cá." if scope == "specific" && SpeciesMatch.names(species).empty?
        end
        target = nil
        if kind == "nearest"
          raw_target = item["target_grams"]
          raise ArgumentError, "Nhập trọng lượng mục tiêu từ 0,001 đến 1.000 kg." unless raw_target.is_a?(Integer) && raw_target.between?(1, 1_000_000)
          target = raw_target
        end
        minimum = AUTOMATIC.key?(kind) ? item.fetch("min_weight_grams", kind == "most" ? 0 : nil) : nil
        priority = AUTOMATIC.key?(kind) ? item["priority"] : nil
        tie = AUTOMATIC.key?(kind) ? (item["tie_break"] || "earliest") : "earliest"
        raise ArgumentError, "Trọng lượng tối thiểu không hợp lệ." unless minimum.nil? || (minimum.is_a?(Integer) && minimum.between?(0, 1_000_000))
        raise ArgumentError, "Ưu tiên phải từ 1 đến 20." unless priority.nil? || (priority.is_a?(Integer) && priority.between?(1, 20))
        raise ArgumentError, "Quy tắc đồng hạng không hợp lệ." unless %w[earliest latest].include?(tie)
        if AUTOMATIC.key?(kind)
          signature = [kind, species.downcase, target, minimum, scope]
          raise ArgumentError, "Hạng mục tự động trùng tiêu chí." if auto.include?(signature)
          auto << signature
        end
        title = field(item["title"], 100).presence || AUTOMATIC[kind]
        raise ArgumentError, "Hãy nhập tên hạng mục." if title.blank?
        row = { "key" => key, "kind" => kind, "title" => title, "prize" => field(item["prize"], 250),
          "criteria" => field(item["criteria"], 500), "species" => species, "target_grams" => target,
          "min_weight_grams" => minimum, "priority" => priority, "tie_break" => tie }
        row["species_scope"] = scope if scope
        row["decision_mode"] = item["decision_mode"] == "automatic" ? "automatic" : "manual" if MANUAL_CONFIRM.include?(kind)
        row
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
      MANUAL.include?(category["kind"]) || (MANUAL_CONFIRM.include?(category["kind"]) && category["decision_mode"] != "automatic")
    end
  end
end
