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
      recording_mode: "flexible", title: "Kiểm thử 051", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "130", starts_at: local(3.hours.ago), ends_at: local(2.hours.from_now),
      min_weight_kg: "0", one_award_per_seat: "false", rules: "Kiểm thử nội bộ", award_categories_json: categories.to_json } }
    expect(response.status).to eq(201)
    SoraeTournaments::Tournament.find(response.parsed_body["id"])
  end

  it "reopens STT before start and reorders assigned and received entries by immutable ID" do
    t = create_competition
    base = "/giai-dau/#{t.id}"
    post "#{base}/entries.json", params: { operation: "add", name: "Anh A", quantity: "3" }
    expect(response.status).to eq(200)
    a, b, c = t.entries.order(:entry_number).to_a
    [a, b].each_with_index do |entry, i|
      post "#{base}/entries.json", params: { operation: "assign", entry_id: entry.id, entry_number: entry.entry_number, seat: i + 1 }
      expect(response.status).to eq(200)
    end
    post "#{base}/entries.json", params: { operation: "receive_batch", entry_numbers: "1", receive_settings: [{ id: a.id, started_at: local(10.minutes.ago), ends_at: local(4.hours.from_now), name: "Người câu A" }].to_json }
    expect(response.status).to eq(200)
    a.reload
    expect(a.received_at).to be_present
    before = t.entries.index_by(&:id).transform_values { |e| e.attributes.except("entry_number", "updated_at") }
    post "#{base}/entries.json", params: { operation: "lock_order", enabled: "true" }
    expect(response.status).to eq(200)
    post "#{base}/entries.json", params: { operation: "lock_order", enabled: "false" }
    expect(response.status).to eq(200)
    ids = [c.id, b.id, a.id]
    post "#{base}/entries.json", params: { operation: "reorder", entry_ids: ids.join(","), previous_entry_ids: [a.id, b.id, c.id].join(",") }
    expect(response.status).to eq(200)
    expect(t.entries.order(:entry_number).pluck(:id)).to eq(ids)
    expect(t.entries.index_by(&:id).transform_values { |e| e.attributes.except("entry_number", "updated_at") }).to eq(before)
    post "#{base}/entries.json", params: { operation: "reorder", entry_ids: ids.reverse.join(","), previous_entry_ids: [a.id, b.id, c.id].join(",") }
    expect(response.status).to eq(422)
    post "#{base}/entries.json", params: { operation: "assign", entry_id: c.id, entry_number: 3, seat: 3 }
    expect(response.status).to eq(422)
    t.update!(status: "running", actual_started_at: Time.current)
    post "#{base}/entries.json", params: { operation: "reorder", entry_ids: ids.reverse.join(",") }
    expect(response.status).to eq(422)
  end
end
