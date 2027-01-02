# frozen_string_literal: true
require "set"
module ::SoraeTournaments
  class GiftAllocation
    # Linked visits are authoritative. For standalone seats use the original
    # check-in/new-session event, not the current occupant of a reused seat.
    class Sessions
      def initialize(t)
        @events = t.seat_events.order(:id).to_a
        @cache = {}
        @visits = {}
        if defined?(::SoraeManager::TournamentVisit)
          ::SoraeManager::TournamentVisit.where(tournament_id: t.id).includes(:visit).each do |link|
            @visits[link.visit_id] = link.visit&.guest_name
          end
        end
      end
      def for(record)
        return ["visit:#{record.manager_visit_id}", @visits[record.manager_visit_id]] if record.manager_visit_id
        @cache[record.id] ||= standalone(record)
      end
      def standalone(record)
        first = record.confirmed_window? ? record.catch_confirmed_from : (record.caught_at || record.weighed_at)
        last = record.confirmed_window? ? record.catch_confirmed_until : first
        active = {}
        @events.each do |e|
          next unless %w[check_in new_session supplement move check_out].include?(e.action)
          effective = %w[check_in new_session supplement].include?(e.action) ? (e.session_starts_at || e.created_at) : e.created_at
          next if effective > first
          case e.action
          when "check_in", "new_session", "supplement"
            active.delete(e.seat)
            active[e.target_seat || e.seat] = ["session:#{e.id}", e.angler_label]
          when "move"
            previous = active.delete(e.seat)
            active[e.target_seat] = previous if previous && e.target_seat
          when "check_out"
            active.delete(e.seat)
          end
        end
        # For broad confirmation windows spanning a seat change do not attribute
        # to a named person. Legacy unknown identity stays separate from any known visit.
        ambiguous = @events.any? do |e|
          %w[check_in new_session move check_out supplement].include?(e.action) &&
            [e.seat, e.target_seat].include?(record.seat) && e.created_at > first && e.created_at <= last
        end
        known = @events.any? { |e| %w[check_in new_session move check_out supplement].include?(e.action) && [e.seat, e.target_seat].include?(record.seat) }
        (!ambiguous && active[record.seat]) || [known ? "legacy-catch:#{record.id}" : "legacy-seat:#{record.seat}", nil]
      end
      def for_grant(g, fish)
        return [g.session_key, g.recipient_snapshot] if g.session_key.present? && (g.locked_entitlement || g.delivered_at || g.manual_adjustment || g.revoked_at)
        records = g.fish_ids.filter_map { |id| fish[id] }
        identities = records.map { |r| self.for(r) }.uniq { |x| x.first }
        if identities.size == 1
          identities.first
        elsif identities.size > 1
          ["legacy-mixed:#{g.id}", nil]
        else
          [g.session_key.presence || "legacy-seat:#{g.seat}", g.recipient_snapshot]
        end
      end
    end

    # Caller holds the tournament row lock. No historical delivered or frozen
    # entitlement is silently revoked. Revoked adjustments consume their fish
    # IDs for this program, so refresh cannot recreate the removed gift.
    def self.refresh!(t)
      programs = t.gift_programs.order(:id).to_a
      return if programs.empty?
      all_fish = t.weighings.to_a.index_by(&:id)
      fish = all_fish.values.reject { |r| r.voided_at || (r.review_status == "invalid" && r.review_reason == "Không xác nhận cá lên hợp lệ trong giờ thi đấu") }.sort_by { |r| [r.caught_at || r.weighed_at, r.id] }
      sessions = Sessions.new(t)
      used = Hash.new { |h,k| h[k] = [] }
      programs.each do |p|
        p.grants.active.to_a.select { |g| g.delivered_at || g.locked_entitlement || g.manual_adjustment }.each do |g|
          g.fish_ids.each { |id| used[id] << [p.id, g.stackable_snapshot.nil? ? p.stackable : g.stackable_snapshot] }
        end
      end
      programs.each do |p|
        existing = p.grants.to_a
        existing.each do |g|
          key, name = sessions.for_grant(g, all_fish)
          g.update!(session_key: key, recipient_snapshot: g.recipient_snapshot.presence || name) if g.session_key != key || (name.present? && g.recipient_snapshot.blank?)
        end
        fixed = existing.select { |g| !g.revoked_at && (g.delivered_at || g.locked_entitlement || g.manual_adjustment) }
        pending = existing.reject { |g| g.revoked_at || fixed.include?(g) }.index_by(&:fish_ids)
        own = (fixed + existing.select(&:revoked_at)).flat_map(&:fish_ids).to_set
        counts = fixed.map(&:session_key).tally
        remaining = p.stock ? [p.stock - fixed.size, 0].max : fish.length + 1
        groups = Hash.new { |h,k| h[k] = [] }
        wanted = []
        fish.each do |r|
          break if remaining.zero?
          next if own.include?(r.id)
          rule = p.rule_for(r)
          next unless rule
          starts = Time.parse(rule.fetch("starts_at").to_s)
          ends = Time.parse(rule.fetch("ends_at").to_s)
          cutoff = [ends, p.stopped_at, t.stopped_at, t.ends_at].compact.min
          next unless r.within_catch_window?([starts, t.starts_at].max, cutoff) && p.allows_catch?(r)
          min = rule["min_weight_grams"].to_i
          next if min.positive? && (r.weight_grams.nil? || r.weight_grams < min)
          next unless SpeciesMatch.allowed?(rule["species"], r.species)
          other = used[r.id].reject { |id,_| id == p.id }
          next if other.any? && (!rule["stackable"] || other.any? { |_,stack| !stack })
          session, name = sessions.for(r)
          limit = rule["seat_limit"]
          next if limit && counts.fetch(session, 0) >= limit
          group = [session, rule["from"]]
          groups[group] << r.id
          next unless groups[group].length >= rule["fish_per_gift"]
          ids = groups.delete(group)
          wanted << [r, ids, rule, session, name]
          ids.each { |id| used[id] << [p.id, rule["stackable"]] }
          counts[session] = counts.fetch(session, 0) + 1
          remaining -= 1
        end
        keep = wanted.map { |row| row[1] }
        pending.each { |ids,g| g.destroy! unless keep.include?(ids) }
        wanted.each do |r,ids,rule,session,name|
          if pending.key?(ids)
            g = pending[ids]
            g.update!(seat: r.seat, session_key: session, recipient_snapshot: g.recipient_snapshot.presence || name) if g.seat != r.seat || g.session_key != session
            next
          end
          p.grants.create!(weighing_id: r.id, seat: r.seat, fish_ids: ids, session_key: session,
            recipient_snapshot: name, title_snapshot: rule["title"], reward_snapshot: rule["reward"],
            stackable_snapshot: rule["stackable"], approved: !rule["manual"])
        end
      end
    end
  end
end
