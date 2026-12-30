# frozen_string_literal: true

module ::Jobs
  class SoraeRecurringPrograms < ::Jobs::Scheduled
    every 15.minutes

    def execute(_args)
      return unless SiteSetting.sorae_giai_dau_bat
      today = Time.current.in_time_zone("Asia/Ho_Chi_Minh").to_date
      ::SoraeTournaments::Tournament.visible.where(mode: "live", recurrence_auto: true, source_template_id: nil)
        .where.not(status: "cancelled").find_each do |source|
        begin
          source.with_lock do
            next if source.deleted_at || source.status == "cancelled" || !source.recurrence_auto
            next if ::SoraeTournaments::Safe.revoked?(source.owner_id) || source.safe_state == "suspended"
            if defined?(::SoraeManager::Profile) && ::SoraeManager::Profile.column_names.include?("archived_at")
              next if ::SoraeManager::Profile.where(pond_id: source.pond_id).where.not(archived_at: nil).exists?
            end
            next unless source.recurrence_days.include?(today.wday)
            next unless source.starts_at.in_time_zone("Asia/Ho_Chi_Minh").to_date < today
            user = source.owner
            group = Group.find_by(name: SiteSetting.sorae_giai_dau_nhom_chu_ho)
            next unless user && user.active? && !user.suspended? && !user.staged?
            next unless user.admin? || (group && GroupUser.exists?(group_id: group.id, user_id: user.id))
            next if ::SoraeTournaments::Tournament.exists?(source_template_id: source.id, occurrence_date: today)
            ::SoraeTournaments::RecurringCopy.create!(source, today)
          end
        rescue ActiveRecord::RecordNotUnique
          # Unique occurrence key prevents duplicates under concurrent jobs.
          next
        rescue StandardError => e
          Rails.logger.warn("Sorae recurring template #{source.id}: #{e.class}")
        end
      end
    end
  end
end
