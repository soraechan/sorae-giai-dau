# frozen_string_literal: true
module ::SoraeTournaments
  class GiftAllocation
    # Caller must hold the tournament row lock. Delivered gifts are historical
    # records and are never revoked by a later correction or late weigh-in.
    def self.refresh!(t)
      return unless Safe.allowed?(t) && t.safe_digest == Safe.digest(t)
      programs = t.gift_programs.order(:id).to_a
      return if programs.empty?
      fish = t.weighings.valid_records.to_a.sort_by { |r| [r.caught_at || r.weighed_at, r.id] }
      used = {}
      programs.each do |p|
        p.grants.where.not(delivered_at: nil).each do |g|
          g.fish_ids.each { |id| (used[id] ||= []) << p.id }
        end
      end
      nonstack = programs.reject(&:stackable).map(&:id)
      programs.each do |p|
        existing = p.grants.to_a
        delivered = existing.select(&:delivered_at)
        pending = existing.reject(&:delivered_at).index_by(&:fish_ids)
        own = delivered.flat_map(&:fish_ids)
        seat_counts = delivered.map(&:seat).tally
        remaining = p.stock ? [p.stock - delivered.size, 0].max : 3000
        cutoff = [p.ends_at, p.stopped_at, t.stopped_at, t.ends_at].compact.min
        groups = Hash.new { |h,k| h[k] = [] }
        wanted = []
        fish.each do |r|
          break if remaining.zero?
          next unless r.within_catch_window?([p.starts_at, t.starts_at].max, cutoff) && p.allows_catch?(r)
          next if own.include?(r.id) || (p.min_weight_grams.positive? && (r.weight_grams.nil? || r.weight_grams < p.min_weight_grams))
          next if !SpeciesMatch.allowed?(p.species, r.species)
          other = (used[r.id] || []) - [p.id]
          next if other.any? && (!p.stackable || (other & nonstack).any?)
          next if p.seat_limit && seat_counts.fetch(r.seat, 0) >= p.seat_limit
          groups[r.seat] << r.id
          next unless groups[r.seat].length >= p.fish_per_gift
          ids = groups.delete(r.seat)
          wanted << [r, ids]
          ids.each { |id| (used[id] ||= []) << p.id }
          seat_counts[r.seat] = seat_counts.fetch(r.seat, 0) + 1
          remaining -= 1
        end
        keep = wanted.map(&:last)
        pending.each { |ids,g| g.destroy! unless keep.include?(ids) }
        wanted.each do |r,ids|
          if pending.key?(ids)
            pending[ids].update!(seat: r.seat) if pending[ids].seat != r.seat
            next
          end
          p.grants.create!(weighing_id: r.id, seat: r.seat, fish_ids: ids, approved: !p.manual)
        end
      end
    end
  end
end
