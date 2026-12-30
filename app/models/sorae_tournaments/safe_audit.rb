# frozen_string_literal: true
module ::SoraeTournaments
  class SafeAudit < ::ActiveRecord::Base
    self.table_name = "sorae_safe_audits"
    # Independent of tournament deletion; never expose update or deletion APIs.
    def readonly?
      persisted?
    end
  end
end
