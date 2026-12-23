# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:operator_user, :user)
  fab!(:viewer, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }

  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end

  def create_live
    sign_in(admin)
    post "/giai-dau/create.json", params: { tournament: { mode: "live", program_kind: "tournament",
      recording_mode: "flexible", title: "Thử 022", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "80", starts_at: local(2.hours.ago), ends_at: local(2.hours.from_now),
      rules: "Nội quy", qualifying_species: "Cá chép", min_weight_kg: "1", one_award_per_seat: "false",
      award_categories_json: [{ key: "most", kind: "most", min_weight_grams: 0 }].to_json } }
    expect(response.status).to eq(201)
    SoraeTournaments::Tournament.find(response.parsed_body["id"])
  end

  it "limits grant, private data, copy, privacy and deletion to authorized roles, revokes write access" do
    t = create_live
    flags = SoraeTournaments::Visibility::FIELDS.index_with { false }
    post "/giai-dau/#{t.id}/privacy.json", params: { mode: "private", fields: flags.to_json }
    expect(response.status).to eq(200)
    2.times do
      post "/giai-dau/#{t.id}/operators.json", params: { username: "@#{operator_user.username}" }
      expect(response.status).to eq(200)
    end
    expect(t.operators.count).to eq(1)
    sign_in(operator_user)
    get "/giai-dau/list.json", params: { mine: "true" }
    expect(response.parsed_body["items"].map { |i| i["id"] }).to include(t.id)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body).to include("can_manage" => true, "can_delete" => false, "can_manage_privacy" => false)
    get "/giai-dau/#{t.id}/operators.json"
    expect(response.status).to eq(403)
    post "/giai-dau/#{t.id}/operators.json", params: { username: viewer.username }
    expect(response.status).to eq(403)
    post "/giai-dau/#{t.id}/privacy.json", params: { mode: "public", fields: flags.to_json }
    expect(response.status).to eq(403)
    post "/giai-dau/#{t.id}/copy.json"
    expect(response.status).to eq(403)
    delete "/giai-dau/#{t.id}.json"
    expect(response.status).to eq(403)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{t.id}.json", params: { tv: "true" }
    expect(response.parsed_body["can_manage"]).to eq(false)
    expect(response.parsed_body).not_to have_key("can_manage_operators")
    sign_in(admin)
    delete "/giai-dau/#{t.id}/operators/#{operator_user.id}.json"
    expect(response.status).to eq(200)
    sign_in(operator_user)
    get "/giai-dau/#{t.id}.json"
    expect(response.status).to eq(404)
    post "/giai-dau/#{t.id}/seat-status.json", params: { seat: "34", seat_action: "check_in" }
    expect(response.status).to eq(404)
  end

  it "receives a forgotten seat and records a catch atomically, rejects conflicts and counts independently of common weight" do
    t = create_live
    post "/giai-dau/#{t.id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
    key = SecureRandom.uuid
    payload = { seat: "34", species: "Cá chép", fish_quantity: "2", request_key: key,
      quick_receive: "true", quick_reserved: "false", quick_start: local(1.hour.ago) }
    2.times do
      post "/giai-dau/#{t.id}/weighings.json", params: payload
      expect(response.status).to eq(200)
    end
    expect(t.weighings.count).to eq(2)
    expect(t.seat_assignments.find_by(seat: 34).occupied).to eq(true)
    expect(t.seat_events.where(seat: 34).count).to eq(1)
    post "/giai-dau/#{t.id}/weighings.json", params: payload.merge(request_key: SecureRandom.uuid)
    expect(response.status).to eq(422)
    expect(t.weighings.count).to eq(2)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["count_ranking"].first).to include("seat" => 34, "fish_count" => 2)
    expect(response.parsed_body["seats"].find { |s| s["number"] == 34 }).to include("count" => 2, "eligible_fish_count" => 2, "count_rank" => 1)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{t.id}/seat-status.json", params: { seat: "35", seat_action: "check_in", session_starts_at: local(1.hour.ago) }
    expect(response.status).to eq(200)
    post "/giai-dau/#{t.id}/seat-status.json", params: { seat: "36", seat_action: "check_in", session_starts_at: local(1.hour.from_now) }
    expect(response.status).to eq(422)
  end
end
