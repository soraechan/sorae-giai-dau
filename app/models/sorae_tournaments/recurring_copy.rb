# frozen_string_literal: true
require "securerandom"
module ::SoraeTournaments
  class RecurringCopy
    def self.create!(source, date)
      source.pond&.lock!
      return if source.pond&.manager_archived?
      offset = (date - source.starts_at.in_time_zone("Asia/Ho_Chi_Minh").to_date).to_i.days
      attrs = source.attributes.slice("title", "pond_name", "pond_id", "address", "fishing_type", "fee_vnd",
        "fee_text", "capacity", "rules", "rules_blocks", "rules_markdown", "prizes", "prizes_markdown", "mode", "program_kind", "recording_mode",
        "award_mode", "award_biggest", "award_smallest", "award_categories", "qualifying_species", "min_weight_grams",
        "one_award_per_seat", "photo_required", "seat_warning_minutes", "suppress_legacy_pond_logo", "visibility_mode", "visibility_fields", "manager_managed")
      if source.manager_managed? && defined?(::SoraeManager::Profile)
        profile = ::SoraeManager::Profile.find_by(pond_id: source.pond_id)
        attrs["capacity"] = profile.seat_count if profile
      end
      if attrs["award_categories"].present?
        attrs["award_categories"] = attrs["award_categories"].map do |row|
          AwardConfiguration::MANUAL_CONFIRM.include?(row["kind"]) ? row.merge("decision_mode" => "manual") : row
        end
      end
      created = Tournament.create!(attrs.merge("owner_id" => source.owner_id, "status" => "open",
        "starts_at" => source.starts_at + offset, "ends_at" => source.ends_at + offset,
        "source_template_id" => source.id, "occurrence_date" => date, "manual_count" => 0,
        "share_token" => (SecureRandom.hex(24) if source.visibility_mode == "link"), "manual_award_results" => {}, "recurrence_days" => source.recurrence_days))
      ids = {}
      source.media_items.where(kind: %w[event_logo pond_logo prize_photo rule_photo]).includes(:upload).each do |media|
        next unless media.upload && !media.upload.secure?
        item = created.media_items.create!(kind: media.kind, award_key: media.award_key, upload: media.upload,
          caption: media.caption, created_by_id: source.owner_id)
        ids[media.id] = item.id
      end
      if source.rules_blocks.present?
        blocks = source.rules_blocks.filter_map do |block|
          next block if block["type"] == "text"
          block.merge("media_id" => ids[block["media_id"]]) if ids[block["media_id"]]
        end
        created.update!(rules_blocks: blocks)
      end
      source.gift_programs.each do |gift|
        created.gift_programs.create!(gift.attributes.except("id", "tournament_id", "created_at", "updated_at", "stopped_at", "pause_windows", "permanently_stopped", "rule_history", "effective_from").merge(
          "starts_at" => gift.starts_at + offset, "ends_at" => gift.ends_at + offset))
      end
      created
    end
  end
end
