# frozen_string_literal: true

module ::SoraeTournaments
  # A physical seat is reusable. Award and catch identity is the visit, not
  # the occupant of the seat at the time someone opens the leaderboard.
  class Participation
    def initialize(t)
      @t = t
      @resolver = GiftAllocation::Sessions.new(t)
      @fish = t.weighings.to_a.index_by(&:id)
      @rows = {}
      if defined?(::SoraeManager::TournamentVisit)
        ::SoraeManager::TournamentVisit.where(tournament_id: t.id).includes(:visit).each do |link|
          v = link.visit
          next unless v
          @rows["visit:#{v.id}"] = { seat: link.seat, start: v.started_at, finish: link.released_at || v.closed_at, name: v.guest_name, recorded: link.created_at || v.created_at }
        end
      end
      active = {}
      t.seat_events.order(:id).each do |e|
        # Linked Manager visits already carry authoritative timestamps.
        linked_event = @rows.any? do |k,r|
          next false unless k.start_with?("visit:") && r[:seat] == e.seat
          if e.action == "check_out"
            r[:finish] && (r[:finish] - e.created_at).abs < 5
          else
            same_start = e.session_starts_at && r[:start] && (r[:start] - e.session_starts_at).abs < 1
            # Manager logs check-in just before creating the link in the same
            # transaction. Recognize it even after the visit start is edited.
            same_record = e.action == "check_in" && r[:recorded] && (r[:recorded] - e.created_at).abs < 2
            same_start || same_record
          end
        end
        next if linked_event
        case e.action
        when "check_in", "new_session", "supplement"
          @rows[active[e.seat]][:finish] ||= e.session_starts_at || e.created_at if active[e.seat]
          key = "session:#{e.id}"
          @rows[key] = {seat: e.target_seat || e.seat, start: e.session_starts_at || e.created_at, finish: nil, name: e.angler_label, recorded: e.created_at}
          active.delete(e.seat)
          active[e.target_seat || e.seat] = key
        when "move"
          key = active.delete(e.seat)
          if key && e.target_seat
            active[e.target_seat] = key
          end
        when "check_out"
          key = active.delete(e.seat)
          @rows[key][:finish] = e.created_at if key
        end
      end
      @fish.each_value do |r|
        key = key_for(r)
        @rows[key] ||= {seat: r.seat, start: nil, finish: nil, name: nil}
      end
      historical = t.manual_award_results.values + t.confirmed_auto_awards.values.filter_map { |r| r["result"] }
      historical.each do |r|
        key = r["session_key"]
        @rows[key] ||= {seat: r["seat"].to_i, start: nil, finish: nil, name: r["recipient"]} if key.present?
      end
    end

    def key_for(r)
      return "visit:#{r.manager_visit_id}" if r.manager_visit_id
      # Do not attribute unlinked legacy fish to the new Manager guest.
      key = @resolver.for(r).first
      return key if key.start_with?("session:") && @rows.key?(key)
      "legacy-seat:#{r.seat}"
    end

    def choices(seat)
      @rows.select { |_,r| r[:seat] == seat.to_i }
    end

    def row_key(row, confirmed_at: nil)
      return nil unless row
      r = row.with_indifferent_access
      return r[:session_key] if r[:session_key].present?
      fish = @fish[r[:id].to_i] if r[:id]
      return key_for(fish) if fish && fish.seat == r[:seat].to_i
      candidates = choices(r[:seat])
      stamp = confirmed_at || r[:confirmed_at]
      if stamp.present?
        moment = Time.iso8601(stamp.to_s) rescue nil
        candidates = candidates.select { |_,v| !moment || !v[:start] || v[:start] <= moment }
      end
      candidates.keys.one? ? candidates.keys.first : "legacy-seat:#{r[:seat]}"
    end

    def current_key(seat)
      choices(seat).select { |k,r| !k.start_with?("legacy-") && r[:finish].nil? }.max_by { |_,r| r[:start] || Time.at(0) }&.first
    end

    def repeated?(seat)
      choices(seat).size > 1
    end

    def info(key)
      @rows[key]
    end

    # Use recorded order, not editable check-in times. An extension retains
    # its original visit key; unknown historical results never acquire a fake ca.
    def ca_label(key)
      row = info(key)
      return "Lượt cũ" unless row && row[:start] && !key.to_s.start_with?("legacy-")
      ordered = choices(row[:seat]).select { |k,r| r[:start] && !k.start_with?("legacy-") }
        .sort_by { |k,r| [(r[:recorded] || r[:start]).to_f, k.split(":").last.to_i, k] }
      index = ordered.index { |k,_| k == key }
      index ? "Ca #{index + 1}" : "Lượt cũ"
    end

    def label(key)
      row = info(key)
      return "Lượt cũ chưa xác định giờ" unless row && row[:start]
      fmt = ->(v) { v.in_time_zone("Asia/Ho_Chi_Minh").strftime("%d/%m %H:%M") }
      "#{ca_label(key)} · Vào #{fmt.call(row[:start])} · #{row[:finish] ? "Ra #{fmt.call(row[:finish])}" : "Chưa trả ô"}"
    end

    def decorate(row, key = nil)
      return row unless row
      key ||= row_key(row)
      seat = row[:seat] || row["seat"]
      row.delete("session_key")
      row[:session_key] = key
      if repeated?(seat)
        row[:session_label] = label(key)
      end
      name = info(key)&.dig(:name)
      if repeated?(seat) || key.to_s.start_with?("legacy-")
        row.delete(:public_angler)
        row.delete("public_angler")
      end
      row[:public_angler] = name if name.present?
      row
    end

    # Before reusing a seat, freeze a confirmed award to the original
    # participation. Unknown ownership remains a historical placeholder;
    # it must never prevent check-in or be attached to a replacement guest.
    def historical_award_key(row, confirmed_at: nil)
      seat = row["seat"].to_i
      key = row_key(row, confirmed_at: confirmed_at)
      return key if choices(seat).key?(key)
      key = "legacy-seat:#{seat}"
      @rows[key] ||= {seat: seat, start: nil, finish: nil, name: nil}
      key
    end

    # Caller holds tournament row lock.
    def preserve_before_reuse!(seat)
      manual = @t.manual_award_results.deep_dup
      auto = @t.confirmed_auto_awards.deep_dup
      categories = AwardConfiguration.effective(@t)
      scorer = AwardScoring::Scorer.new
      existing = scorer.automatic_awards(@t, categories)
      manual.each_value do |row|
        next unless row["seat"].to_i == seat
        key = historical_award_key(row)
        row["session_key"] = key
      end
      auto.each do |award_key, snapshot|
        row = snapshot["result"]
        next unless row && row["seat"].to_i == seat
        key = historical_award_key(row, confirmed_at: snapshot["confirmed_at"])
        category = categories.find { |c| c["key"] == award_key }
        current = category && scorer.auto_award_current?(@t, category, existing[:results][award_key], snapshot)
        row["session_key"] = key
        if current
          snapshot["preserved_visit"] = true
          snapshot["preserved_signature"] = scorer.preserved_signature(@t, category, row)
          snapshot.delete("legacy_review")
        elsif key.start_with?("legacy-") && category
          # A stale/ambiguous confirmation is not silently re-approved. Keep
          # its old result visible, but ask for review only when closing the award.
          snapshot["legacy_review"] = true
        end
      end
      @t.update!(manual_award_results: manual, confirmed_auto_awards: auto) if manual != @t.manual_award_results || auto != @t.confirmed_auto_awards
    end
  end
end
