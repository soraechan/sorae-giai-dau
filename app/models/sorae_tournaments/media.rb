# frozen_string_literal: true

module ::SoraeTournaments
  class Media < ::ActiveRecord::Base
    self.table_name = "sorae_tournament_media"
    belongs_to :tournament, class_name: "SoraeTournaments::Tournament"
    belongs_to :upload, class_name: "::Upload"
    has_many :upload_references, as: :target, dependent: :destroy
    validates :kind, inclusion: { in: %w[event_logo pond_logo award_photo prize_photo rule_photo] }
    validates :award_key, presence: true, format: { with: /\A[a-z0-9_-]{1,50}\z/ }, if: -> { kind == "prize_photo" }
    validates :award_key, absence: true, unless: -> { kind == "prize_photo" }
    validates :caption, length: { maximum: 200 }
    validates :created_by_id, presence: true

    after_create do
      ::UploadReference.ensure_exist!(upload_ids: [upload_id], target: self)
    end
  end
end
