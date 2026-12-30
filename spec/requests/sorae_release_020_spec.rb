# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:viewer, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }

  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end

  def create_program(species: "Cá Chép, Cá Trắm Đen", minimum: "1")
    sign_in(admin)
    attrs = { mode: "live", program_kind: "tournament", recording_mode: "flexible", title: "Thử bản 020",
      pond_name: "Hồ thử", address: "Hà Nội", fishing_type: "Câu đài", capacity: "45",
      starts_at: local(1.hour.ago), ends_at: local(1.hour.from_now), rules: "Nội quy",
      qualifying_species: species, min_weight_kg: minimum, one_award_per_seat: "false",
      award_categories_json: [{ key: "biggest", kind: "biggest", species: "Cá chép; Cá trắm đen" },
        { key: "most", kind: "most", species: "cá chép, cá trắm đen", min_weight_grams: 0 }].to_json }
    post "/giai-dau/create.json", params: { tournament: attrs }
    expect(response.status).to eq(201)
    SoraeTournaments::Tournament.find(response.parsed_body["id"])
  end

  def start(t)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
  end

  def report_fish(t, seat:, species:, weight: nil, quantity: 1, key: SecureRandom.uuid)
    post "/giai-dau/#{t.id}/weighings.json", params: { seat: seat, species: species, weight_kg: weight,
      fish_quantity: quantity, request_key: key }
    expect(response.status).to eq(200)
    t.weighings.order(:id).last
  end

  it "matches exact species names in a list, normalizes Unicode, and repairs a legacy 6.9 kg result" do
    t = create_program
    start(t)
    fish = report_fish(t, seat: 7, species: " CÁ   CHÉP ".unicode_normalize(:nfd), weight: "6.9")
    expect(fish.qualified).to eq(true)
    expect(report_fish(t, seat: 8, species: "Cá trắm đen", weight: "2.5").qualified).to eq(true)
    expect(report_fish(t, seat: 9, species: "Cá chép giòn", weight: "7").qualified).to eq(false)
    pending = report_fish(t, seat: 7, species: "Cá chép")
    expect(pending.qualification_note).to eq("Chờ cân để xét điều kiện")
    unknown = report_fish(t, seat: 10, species: "")
    expect(unknown.qualification_note).to eq("Chờ xác định loại cá")
    expect(report_fish(t, seat: 11, species: "Cá chép, Cá trắm đen", weight: "3").qualified).to eq(false)

    fish.update!(qualified: false, qualification_note: "Không thuộc loại cá tính giải")
    sign_in(viewer)
    post "/giai-dau/#{t.id}/requalify.json", params: { confirm: "true" }
    expect(response.status).to eq(403)
    sign_in(admin)
    post "/giai-dau/#{t.id}/requalify.json", params: { confirm: "true" }
    expect(response.status).to eq(200)
    expect(response.parsed_body["affected"]).to eq(1)
    expect(fish.reload.qualified).to eq(true)
    expect(fish.weight_grams).to eq(6900)
    expect(t.weighings.count).to eq(6)
    post "/giai-dau/#{t.id}/requalify.json", params: { confirm: "true" }
    expect(response.parsed_body["affected"]).to eq(0)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["biggest"]["seat"]).to eq(7)
    # The most-fish award has its own zero minimum and includes the pending fish.
    expect(response.parsed_body["count_ranking"].first).to include("seat" => 7, "fish_count" => 2)
    put "/giai-dau/#{t.id}/weighings/#{pending.id}.json", params: { seat: "7", species: "Cá chép",
      weight_kg: "1.5", weighed_at: local(pending.weighed_at), caught_at: local(pending.caught_at), reason: "Bổ sung cân" }
    expect(response.status).to eq(200)
    expect(pending.reload.qualified).to eq(true)
    expect(t.weighings.count).to eq(6)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "settling", early_confirm: "true" }
    post "/giai-dau/#{t.id}/transition.json", params: { target: "finished" }
    post "/giai-dau/#{t.id}/requalify.json", params: { confirm: "true" }
    expect(response.status).to eq(422)
  end

  it "allows unweighed fish without a common minimum or filter and respects per-award species" do
    t = create_program(species: "", minimum: "0")
    start(t)
    expect(report_fish(t, seat: 1, species: "Cá rô").qualified).to eq(true)
    expect(report_fish(t, seat: 2, species: "Cá chép").qualified).to eq(true)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["count_ranking"].map { |r| r["seat"] }).to eq([2])
  end

  it "keeps gift stock reserved, separates gift criteria, prevents double additions and hides manager-only fields" do
    t = create_program(species: "Cá chép")
    post "/giai-dau/#{t.id}/gift-program.json", params: { title: "Tặng quà", reward: "Một con gà",
      starts_at: local(t.starts_at), ends_at: local(t.ends_at), stock: "2", species: "Cá trắm đen, Cá rô", manual: "true" }
    expect(response.status).to eq(200)
    p = t.gift_programs.last
    # Editing is available while there are no awarded gifts.
    post "/giai-dau/#{t.id}/gift-program.json", params: { gift_id: p.id, operation: "edit", title: "Tặng gà",
      reward: p.reward, starts_at: local(t.starts_at), ends_at: local(t.ends_at), stock: "2", species: p.species, manual: "true" }
    expect(response.status).to eq(200)
    expect(p.reload.title).to eq("Tặng gà")
    start(t)
    fish = report_fish(t, seat: 1, species: "Cá trắm đen", quantity: 3)
    expect(fish.qualified).to eq(false)
    expect(p.grants.count).to eq(2)
    expect(p.grants.where(approved: false).count).to eq(2)
    post "/giai-dau/#{t.id}/gift-program.json", params: { gift_id: p.id, operation: "stock", stock: "1" }
    expect(response.status).to eq(422)
    expect(p.reload.stock).to eq(2)
    post "/giai-dau/#{t.id}/gift-program.json", params: { gift_id: p.id, operation: "edit", stock: "2" }
    expect(response.status).to eq(422)
    g = p.grants.first
    post "/giai-dau/#{t.id}/gift-deliver.json", params: { gift_id: p.id, grant_id: g.id, operation: "approve" }
    post "/giai-dau/#{t.id}/gift-deliver.json", params: { gift_id: p.id, grant_id: g.id, operation: "deliver" }
    expect(g.reload.delivered_at).to be_present
    key = SecureRandom.uuid
    2.times do
      post "/giai-dau/#{t.id}/gift-program.json", params: { gift_id: p.id, operation: "add_stock", stock_delta: "2", request_key: key }
      expect(response.status).to eq(200)
    end
    expect(p.reload.stock).to eq(4)
    expect(p.grants.count).to eq(3)
    expect(g.reload.delivered_at).to be_present
    get "/giai-dau/#{t.id}.json"
    row = response.parsed_body["gifts"].first
    expect(row).to include("remaining" => 1, "allocated" => 3, "delivered" => 1, "pending_approval" => 2, "pending_delivery" => 0)
    sign_in(viewer)
    get "/giai-dau/#{t.id}.json"
    row = response.parsed_body["gifts"].first
    expect(row.keys & %w[can_edit pending_approval pending_delivery seat_limit manual stackable fish_per_gift]).to be_empty
    post "/giai-dau/#{t.id}/gift-program.json", params: { gift_id: p.id, operation: "add_stock", stock_delta: "1", request_key: SecureRandom.uuid }
    expect(response.status).to eq(403)
  end

  it "keeps prior gift names, handles explicit batches and partial adjustment without replay" do
    t = create_program(species: "", minimum: "0")
    attrs = { title: "Tặng gà", reward: "Một con gà", starts_at: local(t.starts_at),
      ends_at: local(t.ends_at), stock: "10", manual: "true" }
    post "/giai-dau/#{t.id}/gift-program.json", params: attrs
    expect(response.status).to eq(200)
    p = t.gift_programs.last
    start(t)
    report_fish(t, seat: 1, species: "Cá chép", quantity: 2)
    prior_ids = p.grants.order(:id).pluck(:id)
    expect(prior_ids.size).to eq(2)
    travel 1.minute do
      post "/giai-dau/#{t.id}/gift-program.json", params: attrs.merge(gift_id: p.id, operation: "edit", title: "Tặng cám", reward: "Một túi cám")
      expect(response.status).to eq(200)
      report_fish(t, seat: 1, species: "Cá chép")
      expect(p.grants.where(id: prior_ids).map(&:reward_label).uniq).to eq(["Một con gà"])
      expect(p.grants.order(:id).last.reward_label).to eq("Một túi cám")
      key = SecureRandom.uuid
      req = { gift_id: p.id, operation: "approve_batch", grant_ids: prior_ids.join(","), request_key: key }
      2.times do
        post "/giai-dau/#{t.id}/gift-deliver.json", params: req
        expect(response.status).to eq(200)
      end
      expect(p.grants.where(approved: true).count).to eq(2)
      post "/giai-dau/#{t.id}/gift-deliver.json", params: {gift_id: p.id, operation: "deliver_batch", grant_ids: prior_ids.first.to_s, request_key: SecureRandom.uuid}
      expect(response.status).to eq(200)
      expect(p.grants.where.not(delivered_at: nil).count).to eq(1)
      post "/giai-dau/#{t.id}/gift-deliver.json", params: {gift_id: p.id, operation: "adjust", grant_ids: prior_ids.join(","), delta: "-1", reason: "Điều chỉnh quà chưa trao", request_key: SecureRandom.uuid}
      expect(response.status).to eq(200)
      expect(p.grants.where.not(revoked_at: nil).count).to eq(1)
      expect(p.grants.where.not(delivered_at: nil).count).to eq(1)
      expect(p.grants.active.count).to eq(2)
    end
  end
end
