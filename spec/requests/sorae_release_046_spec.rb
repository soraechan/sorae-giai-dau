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
      recording_mode: "flexible", title: "Kiểm thử 046", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "130", starts_at: local(3.hours.ago), ends_at: local(2.hours.from_now),
      min_weight_kg: "0", one_award_per_seat: "false", rules: "Kiểm thử nội bộ", award_categories_json: categories.to_json } }
    expect(response.status).to eq(201)
    SoraeTournaments::Tournament.find(response.parsed_body["id"])
  end

  it "assigns stable STT, groups, range locks, attendance, swaps and late additions" do
    t = create_competition
    base = "/giai-dau/#{t.id}"
    post "#{base}/competition-setup.json", params: { excluded_seats: "126-130" }
    expect(response.status).to eq(200)
    post "#{base}/entries.json", params: { operation: "add", name: "Anh A", quantity: "3" }
    expect(response.status).to eq(200)
    post "#{base}/entries.json", params: { operation: "add", name: "Anh B", quantity: "5" }
    expect(response.status).to eq(200)
    expect(t.entries.order(:entry_number).pluck(:entry_number)).to eq((1..8).to_a)
    a = t.entries.find_by!(entry_number: 1)
    expect(t.entries.where(group_key: a.group_key).count).to eq(3)
    post "#{base}/entries.json", params: { operation: "attendance_group", group_key: a.group_key }
    expect(response.status).to eq(200)
    [1, 2].each do |n|
      post "#{base}/entries.json", params: { operation: "assign", entry_number: n.to_s, seat: n.to_s }
      expect(response.status).to eq(200)
    end
    post "#{base}/entries.json", params: { operation: "swap", entry_number: "1", other_number: "2", reason: "Sửa kết quả bốc" }
    expect(response.status).to eq(200)
    expect(a.reload.seat).to eq(2)
    post "#{base}/entries.json", params: { operation: "delete", entry_number: "8", reason: "Khách hủy" }
    expect(response.status).to eq(200)
    post "#{base}/entries.json", params: { operation: "close_attendance" }
    expect(response.status).to eq(200)
    expect(t.reload.attendance_closed_at).to be_present
    post "#{base}/entries.json", params: { operation: "add", name: "Khách muộn", quantity: "1" }
    expect(response.status).to eq(200)
    expect(t.entries.maximum(:entry_number)).to eq(9)
    expect(t.entries.exists?(entry_number: 8)).to eq(false)
    post "#{base}/transition.json", params: { target: "running" }
    expect(response.status).to eq(422)
    post "#{base}/transition.json", params: { target: "running", entry_confirm: "true" }
    expect(response.status).to eq(200)
  end
end
