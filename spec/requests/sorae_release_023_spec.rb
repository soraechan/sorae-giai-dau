# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:viewer, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }

  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end

  def create_live(categories)
    sign_in(admin)
    post "/giai-dau/create.json", params: { tournament: { mode: "live", program_kind: "tournament",
      recording_mode: "flexible", title: "Thử 023", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "80", starts_at: local(2.hours.ago), ends_at: local(2.hours.from_now),
      rules: "Nội quy", qualifying_species: "Cá chép", min_weight_kg: "1", one_award_per_seat: "false",
      award_categories_json: categories.to_json } }
    expect(response.status).to eq(201)
    t = SoraeTournaments::Tournament.find(response.parsed_body["id"])
    post "/giai-dau/#{t.id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
    t
  end

  def catch_fish(t, params)
    post "/giai-dau/#{t.id}/weighings.json", params: { seat: "5", species: "Cá chép", request_key: SecureRandom.uuid }.merge(params)
    expect(response.status).to eq(200)
  end

  it "preserves all eight fish and the total after late aggregate weighing and supplementary individual weighing" do
    t = create_live([{ key: "biggest", kind: "biggest" }, { key: "smallest", kind: "smallest" },
      { key: "most", kind: "most", species_scope: "all", min_weight_grams: 0 },
      { key: "total", kind: "total", min_weight_grams: 0 }])
    catch_fish(t, weight_kg: "2")
    catch_fish(t, weight_kg: "4")
    catch_fish(t, fish_quantity: "6")
    ids = t.weighings.order(:id).pluck(:id)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
    payload = { seat: "5", weight_kg: "26.5", fish_ids_json: ids.to_json, request_key: SecureRandom.uuid }
    2.times do
      post "/giai-dau/#{t.id}/bulk-weights.json", params: payload
      expect(response.status).to eq(200)
    end
    expect(t.bulk_weights.count).to eq(1)
    expect(t.bulk_weights.first.residual_grams).to eq(20_500)
    expect(t.weighings.count).to eq(8)
    post "/giai-dau/#{t.id}/bulk-weights.json", params: payload.merge(request_key: SecureRandom.uuid)
    expect(response.status).to eq(422)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body).to include("total_grams" => 26_500, "fish_count" => 8, "weighed_count" => 2, "bulk_only_count" => 6)
    expect(response.parsed_body["awards"].find { |c| c["kind"] == "total" }["result"]).to be_nil
    post "/giai-dau/#{t.id}/manual-award.json", params: { award_key: "total", seat: "5", weight_kg: "26.5" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["awards"].find { |c| c["kind"] == "total" }["result"]).to include("weight_grams" => 26_500, "seat" => 5)
    expect(response.parsed_body["biggest"]["weight_grams"]).to eq(4000)
    fish = t.weighings.where(weight_grams: nil).first
    put "/giai-dau/#{t.id}/weighings/#{fish.id}.json", params: { seat: "5", weight_kg: "9", species: fish.species,
      caught_at: local(fish.caught_at), weighed_at: local(Time.current), reason: "Bổ sung cân riêng cuối ca" }
    expect(response.status).to eq(200)
    expect(t.bulk_weights.first.residual_grams).to eq(11_500)
    expect(t.weighings.count).to eq(8)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body).to include("total_grams" => 26_500, "fish_count" => 8, "weighed_count" => 3, "bulk_only_count" => 5)
    expect(response.parsed_body["biggest"]["weight_grams"]).to eq(9000)
    expect(response.parsed_body["smallest"]["weight_grams"]).to eq(2000)
    post "/giai-dau/#{t.id}/weighings/#{fish.id}/void.json", params: { reason: "Hủy thử nghiệm" }
    expect(response.status).to eq(422)
    post "/giai-dau/#{t.id}/bulk-weights/#{t.bulk_weights.first.id}/void.json", params: { reason: "Cân tổng sai" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body).to include("total_grams" => 15_000, "fish_count" => 8)
  end

  it "leaves earlier event criteria intact until owner explicitly changes head-count rules" do
    t = create_live([{ key: "most", kind: "most", species_scope: "common", min_weight_grams: nil }])
    catch_fish(t, species: "", fish_quantity: "3")
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["count_ranking"]).to be_empty
    payload = { award_key: "most", species_scope: "all", species: "", min_kg: "0", confirm: "true", reason: "Tính tất cả đầu cá" }
    sign_in(viewer)
    post "/giai-dau/#{t.id}/most-criteria.json", params: payload
    expect(response.status).to eq(403)
    get "/giai-dau/#{t.id}/bulk-weight-candidates.json", params: { seat: "5" }
    expect(response.status).to eq(403)
    sign_in(admin)
    post "/giai-dau/#{t.id}/most-criteria.json", params: payload
    expect(response.status).to eq(200)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["count_ranking"].first).to include("seat" => 5, "fish_count" => 3)
    expect(response.parsed_body["history"].all? { |r| r["count_eligible"] }).to eq(true)
    expect(t.weighings.count).to eq(3)
  end

  it "does not use aggregate residual as individual weights or bypass a per-fish minimum" do
    t = create_live([{ key: "biggest", kind: "biggest" }, { key: "total", kind: "total" }])
    catch_fish(t, fish_quantity: "2")
    post "/giai-dau/#{t.id}/bulk-weights.json", params: { seat: "5", weight_kg: "4", fish_ids_json: t.weighings.pluck(:id).to_json, request_key: SecureRandom.uuid }
    expect(response.status).to eq(200)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["total_grams"]).to eq(4000)
    expect(response.parsed_body["biggest"]).to be_nil
    expect(response.parsed_body["awards"].find { |c| c["kind"] == "total" }["result"]).to be_nil
    flags = SoraeTournaments::Visibility::FIELDS.index_with { true }
    flags["total_weight"] = false
    post "/giai-dau/#{t.id}/privacy.json", params: { mode: "public", fields: flags.to_json }
    expect(response.status).to eq(200)
    get "/giai-dau/#{t.id}.json", params: { view: "public" }
    expect(response.parsed_body).not_to have_key("bulk_weights")
    expect(response.parsed_body).not_to have_key("bulk_only_count")
  end
end
