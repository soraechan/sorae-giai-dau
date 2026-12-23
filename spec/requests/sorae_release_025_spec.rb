# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:viewer, :user)
  fab!(:operator_user, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }

  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end

  def create_live(categories, rules: "## Nội quy\n\n* Điều 1\n* Điều 2")
    sign_in(admin)
    post "/giai-dau/create.json", params: { tournament: { mode: "live", program_kind: "tournament",
      recording_mode: "flexible", title: "Thử 025", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "80", starts_at: local(2.hours.ago), ends_at: local(2.hours.from_now),
      rules: rules, rules_markdown: "true", qualifying_species: "Cá chép", min_weight_kg: "2",
      one_award_per_seat: "false", award_categories_json: categories.to_json } }
    expect(response.status).to eq(201)
    t = SoraeTournaments::Tournament.find(response.parsed_body["id"])
    post "/giai-dau/#{t.id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
    t
  end

  def report(t, **params)
    post "/giai-dau/#{t.id}/weighings.json", params: { seat: "5", species: "", request_key: SecureRandom.uuid }.merge(params)
    expect(response.status).to eq(200)
  end

  it "allows the co-operator to edit live scoring but not delete the event" do
    t = create_live([{ key: "most", kind: "most" }])
    report(t, fish_quantity: "2")
    post "/giai-dau/#{t.id}/operators.json", params: { username: operator_user.username }
    expect(response.status).to eq(200)
    sign_in(operator_user)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body).to include("can_edit_scoring" => true, "can_delete" => false)
    proposed = t.award_categories + [{ "key" => "total", "kind" => "total" }]
    put "/giai-dau/#{t.id}/info.json", params: { tournament: { title: "Đã sửa", recording_mode: "count",
      min_weight_kg: "0", qualifying_species: "", photo_required: "false", one_award_per_seat: "true",
      award_categories_json: proposed.to_json }, award_change_confirm: "true", award_change_reason: "Bổ sung hạng mục" }
    expect(response.status).to eq(200)
    expect(t.reload.recording_mode).to eq("count")
    expect(t.weighings.count).to eq(2)
    delete "/giai-dau/#{t.id}.json"
    expect(response.status).to eq(403)
    sign_in(viewer)
    put "/giai-dau/#{t.id}/info.json", params: { tournament: { title: "Không được sửa" } }
    expect(response.status).to eq(403)
  end

  it "confirms provisional awards, detects changed results, and records an audited override without adding fish" do
    t = create_live([{ key: "most", kind: "most" }])
    report(t, fish_quantity: "2")
    get "/giai-dau/#{t.id}.json"
    a = response.parsed_body["awards"].first
    post "/giai-dau/#{t.id}/manual-award.json", params: { award_key: "most", candidate_token: a["candidate_token"], operation: "confirm" }
    expect(response.status).to eq(200)
    report(t, seat: "6", fish_quantity: "3")
    get "/giai-dau/#{t.id}.json"
    a = response.parsed_body["awards"].first
    expect(a).to include("needs_reconfirm" => true)
    expect(a["result"]["seat"]).to eq(6)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(422)
    get "/giai-dau/#{t.id}.json"
    a = response.parsed_body["awards"].first
    post "/giai-dau/#{t.id}/manual-award.json", params: { award_key: "most", candidate_token: a["candidate_token"],
      operation: "override", seat: "5", fish_count: "4", reason: "Chủ hồ đối chiếu kết quả" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    expect(t.weighings.count).to eq(5)
    sign_in(viewer)
    get "/giai-dau/#{t.id}.json"
    a = response.parsed_body["awards"].first
    expect(a["result"]).to include("seat" => 5, "fish_count" => 4, "owner_adjusted" => true)
    expect(a).not_to have_key("candidate_token")
  end
end
