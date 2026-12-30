# frozen_string_literal: true

SoraeTournaments::Engine.routes.draw do
  get "/" => "tournaments#index"
  get "/list" => "tournaments#index", defaults: { format: :json }
  post "/editor-image" => "tournaments#editor_image", defaults: { format: :json }
  post "/create" => "tournaments#create", defaults: { format: :json }
  get "/safe/admin" => "tournaments#safe_admin", defaults: { format: :json }
  post "/safe/global" => "tournaments#safe_global", defaults: { format: :json }
  post "/safe/restrict" => "tournaments#safe_restrict", defaults: { format: :json }
  post "/safe/resolve-report" => "tournaments#safe_resolve_report", defaults: { format: :json }
  post "/:id/safe-submit" => "tournaments#safe_submit", defaults: { format: :json }
  post "/:id/safe-review" => "tournaments#safe_review", defaults: { format: :json }
  post "/:id/safe-hold" => "tournaments#safe_hold", defaults: { format: :json }
  post "/:id/safe-report" => "tournaments#safe_report", defaults: { format: :json }
  get "/:id" => "tournaments#show", defaults: { format: :json }, constraints: { id: /\d+/ }
  put "/:id" => "tournaments#update", defaults: { format: :json }
  delete "/:id" => "tournaments#destroy", defaults: { format: :json }, constraints: { id: /\d+/ }
  get "/:id/operators" => "tournaments#operators", defaults: { format: :json }
  get "/:id/operator-search" => "tournaments#operator_search", defaults: { format: :json }
  post "/:id/operators" => "tournaments#grant_operator", defaults: { format: :json }
  delete "/:id/operators/:user_id" => "tournaments#revoke_operator", defaults: { format: :json }
  post "/:id/privacy" => "tournaments#privacy", defaults: { format: :json }
  post "/:id/spontaneous-gift" => "tournaments#spontaneous_gift", defaults: { format: :json }
  post "/:id/gift-program" => "tournaments#gift_program", defaults: { format: :json }
  post "/:id/gift-deliver" => "tournaments#gift_deliver", defaults: { format: :json }
  get "/:id/report" => "tournaments#report", defaults: { format: :csv }
  post "/:id/recurrence" => "tournaments#recurrence", defaults: { format: :json }
  post "/:id/copy" => "tournaments#copy", defaults: { format: :json }, constraints: { id: /\d+/ }
  post "/:id/restore" => "tournaments#restore", defaults: { format: :json }, constraints: { id: /\d+/ }
  put "/:id/info" => "tournaments#update_info", defaults: { format: :json }
  post "/:id/media" => "tournaments#add_media", defaults: { format: :json }
  delete "/:id/media/:media_id" => "tournaments#remove_media", defaults: { format: :json }
  post "/:id/manual-registration" => "tournaments#manual_registration", defaults: { format: :json }
  post "/:id/registrations/:registration_id/manual-withdraw" => "tournaments#manual_withdraw", defaults: { format: :json }
  post "/:id/register" => "tournaments#register", defaults: { format: :json }
  post "/:id/withdraw" => "tournaments#withdraw", defaults: { format: :json }
  post "/:id/registrations/:registration_id/decision" => "tournaments#decision", defaults: { format: :json }
  post "/:id/registrations/:registration_id/result" => "tournaments#result", defaults: { format: :json }
  post "/:id/transition" => "tournaments#transition", defaults: { format: :json }
  post "/:id/manual-award" => "tournaments#manual_award", defaults: { format: :json }
  post "/:id/seat-status" => "tournaments#seat_status", defaults: { format: :json }
  post "/:id/live-count" => "tournaments#live_count", defaults: { format: :json }
  get "/:id/bulk-weight-candidates" => "tournaments#bulk_weight_candidates", defaults: { format: :json }
  post "/:id/bulk-weights" => "tournaments#bulk_weight", defaults: { format: :json }
  post "/:id/bulk-weights/:bulk_id/void" => "tournaments#void_bulk_weight", defaults: { format: :json }
  post "/:id/most-criteria" => "tournaments#most_criteria", defaults: { format: :json }
  post "/:id/requalify" => "tournaments#requalify", defaults: { format: :json }
  post "/:id/weighings" => "tournaments#weigh", defaults: { format: :json }
  put "/:id/weighings/:weighing_id" => "tournaments#correct_weighing", defaults: { format: :json }
  post "/:id/weighings/:weighing_id/void" => "tournaments#void_weighing", defaults: { format: :json }
  post "/:id/draw" => "tournaments#draw", defaults: { format: :json }
  get "/:pond_slug/:id" => "tournaments#pond_tournament", constraints: { pond_slug: /ho-cau-[a-z0-9-]+/, id: /\d+/ }
  get "/:tournament_slug" => "tournaments#slug_show", constraints: { tournament_slug: /[a-z0-9]+(?:-[a-z0-9]+)+/ }
end

Discourse::Application.routes.append do
  mount ::SoraeTournaments::Engine, at: "/giai-dau"
end
