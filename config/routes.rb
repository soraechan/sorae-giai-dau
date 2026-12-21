# frozen_string_literal: true

SoraeTournaments::Engine.routes.draw do
  get "/" => "tournaments#index"
  get "/list" => "tournaments#index", defaults: { format: :json }
  post "/create" => "tournaments#create", defaults: { format: :json }
  get "/:id" => "tournaments#show", defaults: { format: :json }, constraints: { id: /\d+/ }
  put "/:id" => "tournaments#update", defaults: { format: :json }
  post "/:id/register" => "tournaments#register", defaults: { format: :json }
  post "/:id/withdraw" => "tournaments#withdraw", defaults: { format: :json }
  post "/:id/registrations/:registration_id/decision" => "tournaments#decision", defaults: { format: :json }
  post "/:id/registrations/:registration_id/result" => "tournaments#result", defaults: { format: :json }
  post "/:id/transition" => "tournaments#transition", defaults: { format: :json }
  post "/:id/seat-status" => "tournaments#seat_status", defaults: { format: :json }
  post "/:id/live-count" => "tournaments#live_count", defaults: { format: :json }
  post "/:id/weighings" => "tournaments#weigh", defaults: { format: :json }
  post "/:id/weighings/:weighing_id/void" => "tournaments#void_weighing", defaults: { format: :json }
  post "/:id/draw" => "tournaments#draw", defaults: { format: :json }
end

Discourse::Application.routes.append do
  mount ::SoraeTournaments::Engine, at: "/giai-dau"
end
