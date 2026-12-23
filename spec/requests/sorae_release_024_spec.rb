# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:viewer, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }

  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end

  def create_live(categories, rules: "## Nội quy\n\n* Điều 1\n* Điều 2")
    sign_in(admin)
    post "/giai-dau/create.json", params: { tournament: { mode: "live", program_kind: "tournament",
      recording_mode: "flexible", title: "Thử 024", pond_name: "Hồ thử", address: "Hà Nội",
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

  it "defaults new head count to all fish without weight, preserves raw rules on unrelated edits, and permits audited award changes" do
    t = create_live([{ key: "most", kind: "most" }])
    expect(t.award_categories.first).to include("min_weight_grams" => 0, "species_scope" => "all")
    report(t, fish_quantity: "3")
    raw = t.rules
    put "/giai-dau/#{t.id}/info.json", params: { tournament: { title: "Sửa tên" } }
    expect(response.status).to eq(200)
    expect(t.reload.rules).to eq(raw)
    categories = t.award_categories + [{ "key" => "total", "kind" => "total" }]
    put "/giai-dau/#{t.id}/info.json", params: { tournament: { award_categories_json: categories.to_json } }
    expect(response.status).to eq(422)
    put "/giai-dau/#{t.id}/info.json", params: { tournament: { award_categories_json: categories.to_json },
      award_change_confirm: "true", award_change_reason: "Thêm giải tổng cân" }
    expect(response.status).to eq(200)
    expect(t.reload.award_categories.last).to include("decision_mode" => "manual")
    expect(t.weighings.count).to eq(3)
    post "/giai-dau/#{t.id}/manual-award.json", params: { award_key: "total", seat: "5", weight_kg: "12.5" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["awards"].last["result"]).to include("seat" => 5, "weight_grams" => 12_500)
    expect(t.weighings.where.not(weight_grams: nil).count).to eq(0)
    expect(t.change_logs.where(action: "Điều chỉnh hạng mục trao giải").exists?).to eq(true)
  end

  it "only allocates fish caught outside a pause and retains delivered gifts" do
    freeze_time
    t = create_live([{ key: "most", kind: "most" }])
    post "/giai-dau/#{t.id}/gift-program.json", params: { title: "Tặng gà", reward: "1 gà",
      starts_at: local(t.starts_at), ends_at: local(t.ends_at), stock: "10", min_weight_kg: "0", stackable: "true" }
    expect(response.status).to eq(200)
    gift = t.gift_programs.last
    report(t, fish_quantity: "1")
    expect(gift.grants.count).to eq(1)
    post "/giai-dau/#{t.id}/gift-deliver.json", params: { gift_id: gift.id, grant_id: gift.grants.first.id, operation: "deliver" }
    expect(response.status).to eq(200)
    travel_to 2.minutes.from_now
    post "/giai-dau/#{t.id}/gift-program.json", params: { gift_id: gift.id, operation: "pause" }
    expect(response.status).to eq(200)
    travel_to 1.minute.from_now
    report(t, fish_quantity: "1")
    expect(gift.grants.count).to eq(1)
    travel_to 1.minute.from_now
    post "/giai-dau/#{t.id}/gift-program.json", params: { gift_id: gift.id, operation: "resume" }
    expect(response.status).to eq(200)
    travel_to 1.minute.from_now
    report(t, fish_quantity: "1")
    expect(gift.grants.count).to eq(2)
    expect(gift.grants.where.not(delivered_at: nil).count).to eq(1)
    expect(gift.reload.pause_windows.first["until"]).to be_present
    expect(t.weighings.count).to eq(3)
  end
end
