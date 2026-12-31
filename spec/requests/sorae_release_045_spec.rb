# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  before do
    SiteSetting.sorae_giai_dau_bat = true
    sign_in(admin)
  end

  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end

  def create_competition
    categories = [{ key: "points", kind: "most", title: "Nhiều điểm nhất", species_scope: "all",
      species_points: { "Cá chép" => 1, "Trắm đen" => 3 }, min_weight_grams: 1500, strict_min: true, tie_break: "latest" },
      { key: "carp", kind: "biggest", title: "Chép to", species: "Cá chép" }]
    post "/giai-dau/create.json", params: { tournament: { mode: "live", program_kind: "tournament",
      recording_mode: "flexible", title: "Kiểm thử 045", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "130", starts_at: local(3.hours.ago), ends_at: local(2.hours.from_now),
      min_weight_kg: "0", one_award_per_seat: "false", rules: "Kiểm thử nội bộ", award_categories_json: categories.to_json } }
    expect(response.status).to eq(201)
    SoraeTournaments::Tournament.find(response.parsed_body["id"])
  end

  it "isolates 19 locked seats, imports 111 distinct entries, enforces manual draw and accepts long registered names" do
    t = create_competition
    base = "/giai-dau/#{t.id}"
    post "#{base}/competition-setup.json", params: { excluded_seats: (1..19).to_a.join(",") }
    expect(response.status).to eq(200)
    full_name = "Cần thủ " + ("Nguyễn " * 10).strip
    expect(full_name.length).to be > 50
    names = [full_name, full_name] + (3..111).map { |i| "Cần thủ #{i}" }
    post "#{base}/entries.json", params: { operation: "import", entries_text: names.join("\n") }
    expect(response.status).to eq(200)
    expect(t.entries.count).to eq(111)
    expect(t.reload.capacity).to eq(130)
    expect(t.excluded_seats.size).to eq(19)
    a, b = t.entries.order(:id).first(2)
    expect(a.id).not_to eq(b.id)
    post "#{base}/entries.json", params: { operation: "import", entries_text: "Thừa suất" }
    expect(response.status).to eq(422)
    [a, b].each do |entry|
      post "#{base}/entries.json", params: { operation: "attendance", entry_id: entry.id, attendance: "arrived" }
      expect(response.status).to eq(200)
    end
    post "#{base}/entries.json", params: { operation: "assign", entry_id: a.id, seat: "19" }
    expect(response.status).to eq(422)
    post "#{base}/entries.json", params: { operation: "assign", entry_id: a.id, seat: "20" }
    expect(response.status).to eq(200)
    post "#{base}/entries.json", params: { operation: "assign", entry_id: b.id, seat: "20" }
    expect(response.status).to eq(422)
    post "#{base}/seat-status.json", params: { seat: "20", seat_action: "check_in", angler_label: "Sai tên" }
    expect(response.status).to eq(422)
    expect(a.reload.received_at).to be_nil
    post "#{base}/seat-status.json", params: { seat: "20", seat_action: "check_in" }
    expect(response.status).to eq(200)
    expect(a.reload.received_at).to be_present
    expect(a.name).to eq(full_name)
    expect(t.seat_assignments.find_by!(seat: 20).angler_label).to eq(full_name.slice(0, 50))
    expect(b.reload.received_at).to be_nil
  end

  it "enforces strict weight, species points, latest catch tie break, review and separate award delivery" do
    t = create_competition
    base = "/giai-dau/#{t.id}"
    post "#{base}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
    catches = [[20, "2", "Trắm đen", 90, "automatic"], [21, "2", "Cá chép", 80, "automatic"],
      [21, "2", "Cá chép", 70, "automatic"], [21, "2", "Cá chép", 60, "automatic"],
      [22, "1.5", "Trắm đen", 50, "automatic"], [23, "2", "Trắm đen", 40, "pending"]]
    catches.each do |seat, weight, species, minutes, status|
      params = { seat: seat.to_s, weight_kg: weight, species: species, caught_at: local(minutes.minutes.ago),
        review_status: status, request_key: SecureRandom.uuid }
      params[:review_reason] = "Chờ kiểm tra" if status == "pending"
      post "#{base}/weighings.json", params: params
      expect(response.status).to eq(200)
    end
    get "#{base}.json"
    data = response.parsed_body
    expect(data["count_ranking"].map { |r| [r["seat"], r["score"]] }).to eq([[21, 3], [20, 3]])
    expect(data["pending_reviews"]).to eq(1)
    post "#{base}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
    post "#{base}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(422)
    fish = t.weighings.find_by!(seat: 23)
    post "#{base}/weighings/#{fish.id}/review.json", params: { review_status: "invalid", reason: "Không hợp lệ sau kiểm tra" }
    expect(response.status).to eq(200)
    post "#{base}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    get "#{base}.json"
    award = response.parsed_body["awards"].find { |a| a["key"] == "points" }
    expect(award["result"]["seat"]).to eq(21)
    expect(award["delivered"]).to eq(false)
    post "#{base}/award-delivery.json", params: { award_key: "points", operation: "confirm", delivery_token: award["delivery_token"] }
    expect(response.status).to eq(200)
    get "#{base}.json"
    expect(response.parsed_body["awards"].find { |a| a["key"] == "points" }["delivered"]).to eq(true)
  end
end
