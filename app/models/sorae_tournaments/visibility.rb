# frozen_string_literal: true
require "securerandom"
module ::SoraeTournaments
  module Visibility
    FIELDS = %w[identity location schedule capacity booked available seats names sessions fish_count total_weight ranking history photos awards gifts gift_stock gift_history rules].freeze
    def self.flags(t)
      FIELDS.index_with { |key| t.visibility_fields.nil? ? key != "sessions" : t.visibility_fields[key] == true }
    end
    def self.defaults(kind)
      FIELDS.index_with do |key|
        !%w[names sessions].include?(key) &&
          !(kind != "tournament" && %w[booked seats ranking awards].include?(key)) &&
          !(kind == "daily" && %w[available total_weight].include?(key))
      end
    end
    def self.allowed?(t, token)
      return true if t.visibility_mode == "public"
      t.visibility_mode == "link" && t.share_token.present? &&
        ActiveSupport::SecurityUtils.secure_compare(t.share_token, token.to_s)
    end
    def self.share_path(t)
      return nil if t.visibility_mode == "private"
      return (flags(t)["identity"] ? "/giai-dau/#{t.public_slug}" : "/giai-dau?id=#{t.id}") if t.visibility_mode == "public"
      "/giai-dau?id=#{t.id}&access=#{t.share_token}"
    end
    # Filter all representations, not only the visible template. Independent
    # switches hide fields wherever they occur, including secondary summaries.
    def self.filter(data, t)
      f = flags(t)
      data[:display] = f
      data.except!(:operators, :can_manage_operators, :can_manage_privacy)
      data[:can_manage] = false
      data[:can_delete] = false
      data[:visibility_mode] = t.visibility_mode
      data[:share_path] = share_path(t)
      data[:public_path] = data[:share_path] if t.visibility_mode == "link" || !f["identity"]
      data.except!(:owner, :owner_info) unless f["identity"]
      unless f["identity"]
        data[:pond_name] = nil
        data[:pond_path] = data[:pond_slug] = nil
        data[:pond_logo] = data[:event_logo] = nil
        data[:media] = Array(data[:media]).reject { |m| %w[pond_logo event_logo].include?(m[:kind]) }
      end
      data.except!(:address, :fee_text, :fee_vnd, :fishing_type) unless f["location"]
      data[:status_label] = "Đang thi đấu" if !f["schedule"] && data[:status] == "running"
      data.except!(:starts_at, :ends_at, :starts_label, :ends_label, :starts_at_iso, :ends_at_iso, :actual_started_at, :stopped_at, :finished_at) unless f["schedule"]
      data.except!(:capacity, :competition_capacity) unless f["capacity"]
      data.except!(:approved_count, :manual_count, :occupied_count, :reserved_count, :booked_count) unless f["booked"]
      data.except!(:available_count, :vacant_count) unless f["available"]
      data.except!(:weigh_count, :weighed_count, :fish_count, :eligible_count, :caught_seat_count, :latest_id, :latest_seat) unless f["fish_count"]
      data.delete(:points_ranking) unless f["ranking"] && f["fish_count"]
      data.delete(:total_grams) unless f["total_weight"]
      data.delete(:bulk_only_count) unless f["fish_count"] && f["total_weight"]
      data.delete(:bulk_weights) unless f["total_weight"] && f["history"] && f["seats"] && f["fish_count"] && f["schedule"]
      Array(data[:history]).each { |r| r.except!(:count_eligible, :count_reason) unless f["fish_count"] && f["ranking"] }
      data.except!(:rules, :rules_blocks, :rules_html, :rules_markdown) unless f["rules"]
      unless f["awards"]
        Array(data[:category_rankings]).each { |group| group.delete(:title) }
        data.except!(:award_mode, :award_biggest, :award_smallest, :award_categories, :awards, :prizes, :prizes_html, :prizes_markdown, :biggest, :smallest, :most, :one_award_per_seat, :award_photos)
        data[:media] = Array(data[:media]).reject { |m| m[:kind] == "award_photo" }
      end
      data.except!(:ranking, :category_rankings, :count_ranking, :results, :ranking_smallest, :qualifying_species, :min_weight_kg) unless f["ranking"]
      data.except!(:history, :latest_id, :latest_seat) unless f["history"]
      unless f["ranking"] || f["awards"]
        Array(data[:history]).each { |r| r.except!(:qualified, :qualification_note) }
      end
      data[:show_biggest] = data[:show_smallest] = false unless f["awards"] || f["ranking"]
      data[:show_most] = false unless f["awards"] || f["ranking"]
      unless f["photos"]
        # Do not leak image URLs through raw markdown or cooked editor HTML.
        data[:rules_blocks] = data[:rules_blocks].reject { |b| b["type"] == "image" } if data[:rules_blocks]
        %i[rules prizes].each do |field|
          html_key = :"#{field}_html"
          next unless data[html_key]
          fragment = Nokogiri::HTML.fragment(data[html_key])
          fragment.css("img").each { |img| img.ancestors("a").first&.remove }
          fragment.css("img, picture, video, audio, source, iframe, object, embed, .lightbox-wrapper, .image-wrapper").remove
          fragment.css("*").each do |node|
            node.attribute_nodes.each { |attr| node.remove_attribute(attr.name) if attr.name.start_with?("data-") || %w[src srcset style poster].include?(attr.name) }
          end
          # Hide links to uploaded or external images, including attachments/lightboxes.
          fragment.css("a[href]").each do |a|
            href = a["href"].to_s
            if href.match?(%r{upload://|/uploads/|/original/|/optimized/|\.(?:png|jpe?g|webp|gif|svg|avif)(?:[?#]|$)}i)
              a.remove
            end
          end
          data[html_key] = fragment.to_html
          data.delete(field)
        end
        data.delete(:award_photos)
        data[:media] = Array(data[:media]).reject { |m| %w[award_photo prize_photo].include?(m[:kind]) }
      end
      data.except!(:gifts, :spontaneous_gifts, :preview_gift) unless f["gifts"]
      data.delete(:preview_awards) unless f["awards"]
      data[:preview_gift]&.except!(:remaining, :limited, :delivered) unless f["gift_stock"]
      data.except!(:seats, :participants, :repeated_visit_results) unless f["seats"]
      Array(data[:repeated_visit_results]).each do |row|
        row.delete(:session_label) unless f["sessions"] && f["schedule"]
        row.delete(:public_angler) unless f["names"]
        row.delete(:fish_count) unless f["fish_count"]
        row.delete(:delivered_gifts) unless f["gifts"] && f["gift_history"] && f["gift_stock"]
        row.delete(:award_keys) unless f["awards"]
      end
      data.except!(:seat_events, :operations, :change_logs, :registrations, :recurrence_days, :recurrence_auto, :competition_entries, :excluded_seats, :attendance_closed_at, :entry_order_locked_at, :public_entry_list, :protected_seats, :manager_batch_supported, :pending_reviews, :award_delivery_summary)
      # Omit cross-section indicators which could disclose disabled data.
      Array(data[:seats]).each do |s|
        s.except!(:occupied, :reserved, :supplemented, :excluded) unless f["booked"]
        s.except!(:angler_label, :public_angler) unless f["names"]
        s.except!(:session_starts_at, :session_ends_at, :session_starts_iso, :session_ends_iso) unless f["sessions"]
        s.delete(:delivered_gifts) unless f["gifts"] && f["gift_history"] && f["gift_stock"]
        s.delete(:session_fish_count)
        s.delete(:fish_summary) unless f["history"] && f["fish_count"]
        Array(s[:fish_summary]).each { |r| r.delete(:grams) } unless f["total_weight"]
        s.except!(:count, :eligible_fish_count, :count_rank) unless f["fish_count"]
        s.except!(:eligible_fish_count, :count_rank) unless f["ranking"]
        s.delete(:score) unless f["ranking"] && f["fish_count"]
        s.except!(:weight_grams, :min_weight_grams) unless f["history"] || f["ranking"] || f["awards"]
        s.except!(:seat_max_weight_grams, :seat_min_weight_grams) unless f["history"] || f["ranking"]
        s.except!(:most_winner, :auto_awards, :manual_awards, :min_weight_grams, :historical_award_keys) unless f["awards"]
        s.except!(:historical_results, :historical_award_keys) unless f["booked"]
        s.except!(:top_rank, :biggest_rank, :biggest_rank_grams, :smallest_rank, :smallest_rank_grams) unless f["ranking"]
        s.delete(:photo_url) unless f["history"] && f["photos"]
      end
      %i[participants results].each do |key|
        Array(data[key]).each do |r|
          r.except!(:username, :id) unless f["names"]
          r.delete(:fish_count) unless f["fish_count"]
        end
      end
      rows = %i[history ranking count_ranking].flat_map { |key| Array(data[key]) }
      rows += Array(data[:category_rankings]).flat_map { |group| Array(group[:rows]) }
      rows += %i[biggest smallest most].filter_map { |key| data[key] }
      rows += Array(data[:awards]).filter_map { |a| a["result"] }
      rows.each do |row|
        row.except!(:session_key, "session_key")
        row.except!(:score, "score", :species_counts, "species_counts") unless f["ranking"] && f["fish_count"]
        row.except!(:session_label, "session_label") unless f["sessions"] && f["schedule"]
        row.except!(:public_angler, "public_angler") unless f["names"]
      end
      Array(data[:awards]).each do |a|
        a.except!("delivery_conflict", "delivery_token", "delivery_cancel_token", "delivery_note")
        a.delete("delivery_label") unless f["schedule"]
        r = a["result"]
        r&.delete("recipient") unless f["names"]
        if a["manual"] && r
          r.delete("caught_at") unless f["schedule"]
          r.delete("confirmed_at") unless f["schedule"]
        end
        unless f["photos"]
          a.delete("prize_photo")
          r&.delete(:photo_url)
          r&.delete("photo_url")
        end
      end
      %i[history ranking].each do |key|
        Array(data[key]).each { |r| r.delete(:photo_url) unless f["photos"] && f["history"] }
      end
      Array(data[:category_rankings]).each { |group| Array(group[:rows]).each { |r| r.delete(:photo_url) unless f["photos"] && f["history"] } }
      %i[biggest smallest].each { |key| data[key]&.delete(:photo_url) unless f["photos"] && f["history"] }
      Array(data[:gifts]).each do |g|
        g.except!(:stock, :remaining, :allocated, :delivered, :pending_approval, :pending_delivery) unless f["gift_stock"]
        g[:status] = "Chương trình quà" unless f["gift_stock"] && f["schedule"]
        g.except!(:starts_at, :ends_at, :starts_label, :ends_label) unless f["schedule"]
        g.delete(:photo_url) unless f["photos"]
        Array(g[:grants]).each do |r|
          r.delete(:fish_count) unless f["fish_count"]
          r.delete(:public_angler) unless f["names"]
          r.delete(:time_label) unless f["schedule"]
          r.except!(:session_label, :session_ca) unless f["sessions"] && f["schedule"]
        end
        g.delete(:grants) unless f["gift_history"]
        g.delete(:public_groups) unless f["gift_history"] && f["gift_stock"] && f["seats"]
        Array(g[:public_groups]).each do |r|
          r.except!(:session_label, :session_ca) unless f["sessions"] && f["schedule"]
        end
      end
      data.delete(:spontaneous_gifts) unless f["gift_history"]
      Array(data[:spontaneous_gifts]).each do |g|
        g.except!("recipient", "session_key", "note", "actor_id", "updated_by_id", "cancel_reason", "delivered_snapshot", "delivered_by_id", "delivered_by")
        g.delete("public_angler") unless f["names"]
        g.except!("session_label", "session_ca") unless f["sessions"] && f["schedule"]
        g.delete("value") if g["kind"] == "secret"
        g.except!("value", "kind") unless g["public_value"]
        g.except!("created_at", "updated_at", "delivered_at") unless f["schedule"]
      end
      data
    end
  end
end
