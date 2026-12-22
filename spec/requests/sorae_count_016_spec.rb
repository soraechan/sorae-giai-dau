# frozen_string_literal: true
RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:viewer, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }
  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end
  def create_program(mode:, kind: "tournament", categories: nil, minimum: "0")
    sign_in(admin)
    attrs = { title: "Mini Game 016", pond_name: "Hồ thử", address: "Hà Nội", fishing_type: "Câu đài",
      starts_at: local(1.hour.ago), ends_at: local(2.hours.from_now), capacity: "45", rules: "Cá lên ngay",
      mode: "live", program_kind: kind, recording_mode: mode, min_weight_kg: minimum, one_award_per_seat: "false" }
    attrs[:award_categories_json] = categories.to_json if categories
    post "/giai-dau/create.json", params: { tournament: attrs }
    expect(response.status).to eq(201)
    response.parsed_body["id"]
  end
  def start(id)
    post "/giai-dau/#{id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
  end
  def report_fish(id, **attrs)
    post "/giai-dau/#{id}/weighings.json", params: attrs
  end
  it "keeps legacy mandatory weights, rejects zero, and denies foreign reports" do
    id = create_program(mode: "weight")
    start(id)
    report_fish(id, seat: 1, fish_quantity: 2, request_key: "count-legacy-123456")
    expect(response.status).to eq(422)
    report_fish(id, seat: 1, weight_kg: "0")
    expect(response.status).to eq(422)
    sign_in(viewer)
    report_fish(id, seat: 1, weight_kg: "5")
    expect(response.status).to eq(403)
  end
  it "counts distinct unweighed fish, retries once and gives only eligible gift stock" do
    id = create_program(mode: "count", kind: "event")
    %w[0 2].each do |min|
      post "/giai-dau/#{id}/gift-program.json", params: { title: "Quà #{min}", reward: "Vợt cá",
        starts_at: local(30.minutes.ago), ends_at: local(1.hour.from_now), stock: "2", min_weight_kg: min }
      expect(response.status).to eq(200)
    end
    start(id)
    2.times do
      report_fish(id, seat: 1, fish_quantity: 3, request_key: "count-batch-123456")
      expect(response.status).to eq(200)
    end
    t = SoraeTournaments::Tournament.find(id)
    expect(t.weighings.count).to eq(3)
    expect(t.weighings.pluck(:weight_grams)).to eq([nil, nil, nil])
    expect(t.gift_programs.order(:id).map { |p| p.grants.count }).to eq([2, 0])
    report_fish(id, seat: 1, fish_quantity: 51, request_key: "count-batch-123457")
    expect(response.status).to eq(422)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("fish_count", "weighed_count")).to eq([3, 0])
    expect(response.parsed_body["seats"].first["count"]).to eq(3)
    expect(response.parsed_body["total_grams"]).to be_nil
  end
  it "mixes large, small and number awards and adds weight to the same fish without another grant" do
    categories = [{ key: "big", kind: "biggest" }, { key: "small", kind: "smallest" },
      { key: "most", kind: "most", min_weight_grams: 0 }]
    id = create_program(mode: "flexible", categories: categories, minimum: "1.5")
    start(id)
    report_fish(id, seat: 1, fish_quantity: 3, request_key: "mixed-batch-123456")
    expect(response.status).to eq(200)
    report_fish(id, seat: 2, weight_kg: "7.09")
    expect(response.status).to eq(200)
    report_fish(id, seat: 3, weight_kg: "2.36")
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    data = response.parsed_body
    expect(data["biggest"]["seat"]).to eq(2)
    expect(data["smallest"]["seat"]).to eq(3)
    expect(data["most"].values_at("seat", "fish_count")).to eq([1, 3])
    expect(data.values_at("fish_count", "weighed_count", "total_grams")).to eq([5, 2, 9450])
    t = SoraeTournaments::Tournament.find(id)
    fish = t.weighings.where(weight_grams: nil).first
    put "/giai-dau/#{id}/weighings/#{fish.id}.json", params: { seat: 1, weight_kg: "9", reason: "Bổ sung cân",
      species: fish.species, caught_at: local(fish.caught_at), weighed_at: local(fish.weighed_at) }
    expect(response.status).to eq(200)
    expect(t.weighings.count).to eq(5)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["biggest"]["seat"]).to eq(1)
    post "/giai-dau/#{id}/weighings/#{fish.id}/void.json", params: { reason: "Báo nhầm cá" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("fish_count", "weighed_count")).to eq([4, 2])
    flags = SoraeTournaments::Visibility::FIELDS.index_with { false }
    post "/giai-dau/#{id}/privacy.json", params: { mode: "public", fields: flags.to_json }
    expect(response.status).to eq(200)
    sign_in(viewer)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.keys & %w[fish_count weighed_count total_grams history count_ranking seats awards]).to be_empty
  end
end
