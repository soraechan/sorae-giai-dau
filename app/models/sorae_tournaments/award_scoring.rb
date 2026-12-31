# frozen_string_literal: true
require "digest"

module ::SoraeTournaments
  # Shared scoring used by Live and by Manager before a physical seat is reused.
  module AwardScoring
    def catch_cutoff(t)
      t.stopped_at ? [t.stopped_at, t.ends_at].min : t.ends_at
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
    def review_note(r)
      return nil unless r.respond_to?(:review_status)
      case r.review_status
      when "pending" then "Chờ xác nhận hợp lệ"
      when "invalid" then "Cá không hợp lệ"
      end
    end

    def weight_range_note(t, r, category)
      minimum = category["min_weight_grams"] || t.min_weight_grams
      maximum = category["max_weight_grams"]
      strict = category["strict_min"]
      return "Chờ cân để xét điều kiện" if r.weight_grams.nil? && (minimum.positive? || maximum || strict)
      return nil unless r.weight_grams
      return "Chưa đạt ngưỡng cân (phải lớn hơn)" if strict && r.weight_grams <= minimum
      return "Vượt trọng lượng tối đa" if maximum && r.weight_grams > maximum
      nil
    end

    def points_for(category, r)
      map = category && category["species_points"]
      return 1 if map.blank?
      map.fetch(SpeciesMatch.names(r.species).first, 0)
    end

    def count_group(category, rows)
      result = { fish_count: rows.length }
      if category && category["species_points"].present?
        result[:score] = rows.sum { |r| points_for(category, r) }
        result[:species_counts] = rows.group_by(&:species).transform_values(&:size)
      end
      result
    end

    def most_qualification_note(t, r, category)
      return review_note(r) if review_note(r)
      return "Không thuộc loại cá quy đổi điểm" if points_for(category, r).zero?
      range = weight_range_note(t, r, category)
      return range if range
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
      return "Cần đính chính giờ lên cá để phân định điểm" if category["species_points"].present? && r.confirmed_window?
      nil
    end
    def record_qualification_note(t, r, minimum: t.min_weight_grams)
      return review_note(r) if review_note(r)
      return "Ngoài thời gian tính giải" unless r.within_catch_window?(t.starts_at, catch_cutoff(t))
      qualification_note(t, r.species, r.weight_grams, nil, minimum: minimum)
    end
    def participation(t)
      @participation ||= {}
      @participation[t.id] ||= Participation.new(t)
    end
    def automatic_awards(t, categories, eligible = t.weighings.eligible)
      sessions = participation(t)
      records = eligible.includes(:photo_upload).to_a.reject { |r| review_note(r) }
      all_records = t.weighings.valid_records.includes(:photo_upload).to_a
      reserved = categories.select { |c| AwardConfiguration.manual?(c) }.filter_map { |c| sessions.row_key(t.manual_award_results[c["key"]]) }
      preserved = t.confirmed_auto_awards.select { |key,snapshot| (category = categories.find { |c| c["key"] == key }) && (preserved_valid?(t, category, snapshot) || (snapshot["legacy_review"] && snapshot["result"])) }
      used = t.one_award_per_seat ? (reserved + preserved.values.filter_map { |snapshot| sessions.row_key(snapshot["result"]) }).uniq : []
      results = {}
      winners = {}
      priority = AwardConfiguration::AUTOMATIC.keys
      time = ->(r) { r.caught_at || r.weighed_at }
      categories.reject { |c| AwardConfiguration.manual?(c) }.sort_by { |c| [c["priority"] || priority.index(c["kind"]) + 1, categories.index(c)] }.each do |category|
        kind = category["kind"]
        if (snapshot = preserved[category["key"]])
          result = snapshot["result"].symbolize_keys
          results[category["key"]] = result
          winners[kind] ||= result
          next
        end
        species = category["species"].to_s
        pool = if kind == "most"
          all_records.select { |r| most_qualification_note(t, r, category).nil? }
        else
          source = category["min_weight_grams"].nil? ? records : all_records.select { |r| record_qualification_note(t, r, minimum: category["min_weight_grams"]).nil? }
          source.select { |r| SpeciesMatch.allowed?(species, r.species) }
        end
        pool = pool.reject { |r| review_note(r) || weight_range_note(t, r, category) }
        pool = pool.reject(&:confirmed_window?) if %w[first last].include?(kind)
        pool = pool.select { |r| r.weight_grams.present? } if %w[biggest smallest total nearest].include?(kind)
        pool = pool.reject { |r| used.include?(sessions.key_for(r)) } if t.one_award_per_seat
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
          groups = pool.group_by { |r| sessions.key_for(r) }.map do |key, rows|
            { seat: rows.first.seat, session_key: key, weight_grams: rows.any? { |r| r.weight_grams.present? } ? rows.sum { |r| r.weight_grams || 0 } : nil, reached: rows.map(&time).max }.merge(count_group(category, rows))
          end
          if kind == "total" && (category["min_weight_grams"] || t.min_weight_grams).zero? && !category["strict_min"] && !category["max_weight_grams"]
            # A group residual can compete only if every unweighed member independently meets all non-weight conditions.
            # It never contributes an invented per-fish weight or doubles already recorded individual weights.
            by_id = all_records.index_by(&:id)
            t.bulk_weights.valid_records.each do |g|
              next if g.residual_grams.zero?
              members = g.fish_ids.map { |id| by_id[id] }
              next if members.any?(&:nil?)
              keys = members.map { |r| sessions.key_for(r) }.uniq
              next unless keys.one?
              key = keys.first
              next if t.one_award_per_seat && used.include?(key)
              missing = members.select { |r| r.weight_grams.nil? }
              next if missing.empty? || !missing.all? { |r| record_qualification_note(t, r, minimum: 0).nil? && SpeciesMatch.allowed?(species, r.species) }
              group = groups.find { |row| row[:session_key] == key }
              stamp = missing.map(&time).max
              if group
                group[:weight_grams] += g.residual_grams
                group[:fish_count] += missing.length
                group[:reached] = [group[:reached], stamp].max
              else
                groups << { seat: g.seat, session_key: key, fish_count: missing.length, weight_grams: g.residual_grams, reached: stamp }
              end
            end
          end
          result = groups.min_by { |r| [-(kind == "most" ? (r[:score] || r[:fish_count]) : r[:weight_grams]), tie_time.call(r[:reached]), r[:seat]] }
          result = result.except(:reached) if result
        end
        result = weighing_row(single).merge(session_key: sessions.key_for(single)) if single
        winners[kind] ||= single || result if result
        results[category["key"]] = result
        used << sessions.row_key(result) if result && t.one_award_per_seat
      end
      # When a most-fish category exists, its criteria govern the count ranking.
      counts = if categories.any? { |c| c["kind"] == "most" } || t.recording_mode != "weight"
        primary = categories.find { |c| c["kind"] == "most" }
        count_records = if primary
          all_records.select { |r| most_qualification_note(t, r, primary).nil? }
        else
          records
        end
        count_records.group_by { |r| sessions.key_for(r) }.map { |key, rows| { seat: rows.first.seat, session_key: key, reached: rows.map(&time).max }.merge(count_group(primary, rows)) }
          .sort_by { |r| [-(r[:score] || r[:fish_count]), primary && primary["tie_break"] == "latest" ? -r[:reached].to_f : r[:reached].to_f, r[:seat]] }
          .each_with_index.map { |r, i| r.except(:reached).merge(rank: i + 1) }
      else
        []
      end
      { biggest: winners["biggest"], smallest: winners["smallest"], most: winners["most"], count_ranking: counts, results: results }
    end
    def auto_award_token(t, category, row, legacy: false)
      fields = row && row.slice(:id, :seat, :weight_grams, :fish_count, :species, :caught_at, :weighed_at, :score, :species_counts)
      fields[:session_key] = participation(t).row_key(row) if fields && !legacy && participation(t).repeated?(row[:seat])
      Digest::SHA256.hexdigest([category.except("prize"), t.qualifying_species, t.min_weight_grams,
        t.one_award_per_seat, t.recording_mode, t.starts_at.iso8601, catch_cutoff(t).iso8601, fields].to_json)
    end
    def auto_award_current?(t, category, candidate, snapshot)
      return false unless snapshot.present?
      return false if snapshot["legacy_review"]
      return true if t.status == "finished"
      return preserved_valid?(t, category, snapshot) if snapshot["preserved_visit"]
      snapshot["token"] == auto_award_token(t, category, candidate) ||
        (snapshot.dig("result", "session_key").blank? && snapshot["token"] == auto_award_token(t, category, candidate, legacy: true))
    end
    def datetime_local(value)
      value.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    end
    def datetime_display(value)
      value.in_time_zone("Asia/Ho_Chi_Minh").strftime("%d/%m/%Y · %H:%M")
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

    def preserved_signature(t, category, row)
      sessions = participation(t)
      identity = sessions.row_key(row)
      fish = t.weighings.to_a.select { |r| sessions.key_for(r) == identity }.sort_by(&:id)
      ids = fish.map(&:id)
      records = fish.map { |r| [r.id, r.seat, r.weight_grams, r.species, r.caught_at, r.weighed_at,
        r.catch_confirmed_from, r.catch_confirmed_until, r.voided_at, r.qualified, r.within_catch_window?(t.starts_at, catch_cutoff(t)), *(r.respond_to?(:review_status) && r.review_status != "automatic" ? [r.review_status] : [])] }
      bulk = t.bulk_weights.to_a.select { |g| (g.fish_ids & ids).any? }.sort_by(&:id).map { |g| [g.id,g.weight_grams,g.residual_grams,g.fish_ids,g.voided_at] }
      Digest::SHA256.hexdigest([category.except("prize"),t.qualifying_species,t.min_weight_grams,t.recording_mode,t.one_award_per_seat,t.starts_at.iso8601,identity,records,bulk].to_json)
    end

    def preserved_valid?(t, category, snapshot)
      snapshot && snapshot["preserved_visit"] && snapshot["result"] && snapshot["preserved_signature"] == preserved_signature(t,category,snapshot["result"])
    end
    class Scorer
      include AwardScoring
    end
  end
end
