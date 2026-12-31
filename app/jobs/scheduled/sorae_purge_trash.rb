# frozen_string_literal: true
module ::Jobs
  class SoraePurgeTrash < ::Jobs::Scheduled
    every 1.hour

    def execute(_args)
      return unless SiteSetting.sorae_giai_dau_bat
      ::SoraeTournaments::Tournament.trashed.where("purge_after <= ?", Time.current).find_each do |t|
        begin
          t.with_lock do
            next unless t.deleted_at && t.purge_after && t.purge_after <= Time.current
            # Preserve the Manager ledger/report identity. Never cascade into active visits or reservations.
            if defined?(::SoraeManager::TournamentVisit)
              next if ::SoraeManager::TournamentVisit.where(tournament_id: t.id, released_at: nil).exists?
            end
            if defined?(::SoraeManager::Booking) && ::SoraeManager::Booking.column_names.include?("tournament_id")
              next if ::SoraeManager::Booking.exists?(tournament_id: t.id, status: "reserved")
            end
            if t.manager_managed? || (defined?(::SoraeManager::TournamentVisit) && ::SoraeManager::TournamentVisit.exists?(tournament_id: t.id)) || (defined?(::SoraeManager::Profile) && t.pond_id && ::SoraeManager::Profile.exists?(pond_id: t.pond_id))
              next unless defined?(::SoraeManager::ArchivedProgram) && ::SoraeManager::ArchivedProgram.table_exists?
              ::SoraeManager::ArchivedProgram.preserve!(t)
            end
            t.destroy!
          end
        rescue StandardError => e
          Rails.logger.warn("SORAE trash purge #{t.id}: #{e.class}")
        end
      end
    end
  end
end
