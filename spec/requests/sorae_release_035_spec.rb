# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  before { SiteSetting.sorae_giai_dau_bat = true }

  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end

  it "ranks each weight category independently, excludes unqualified fish and presents audit changes in Vietnamese" do
    sign_in(admin)
    categories = [{ key: "biggest", kind: "biggest", title: "Cá lớn", prize: "5000000" },
                  { key: "smallest", kind: "smallest", title: "Cá nhỏ" }]
    post "/giai-dau/create.json", params: { tournament: { mode: "live", program_kind: "tournament",
      recording_mode: "flexible", title: "Thử 035", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "45", starts_at: local(2.hours.ago), ends_at: local(2.hours.from_now),
      qualifying_species: "Cá chép", min_weight_kg: "1", award_categories_json: categories.to_json } }
    expect(response.status).to eq(201)
    t = SoraeTournaments::Tournament.find(response.parsed_body["id"])
    post "/giai-dau/#{t.id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
    [[1, "8", "Cá chép"], [1, "1.78", "Cá chép"], [2, "12", "Cá chép"],
     [3, "9.22", "Cá chép"], [4, "7.8", "Cá chép"], [5, "50", "Trắm"]].each do |seat, weight, species|
      post "/giai-dau/#{t.id}/weighings.json", params: { seat: seat.to_s, weight_kg: weight, species: species, request_key: SecureRandom.uuid }
      expect(response.status).to eq(200)
    end
    get "/giai-dau/#{t.id}.json"
    data = response.parsed_body
    expect(data["seats"].first).to include("biggest_rank" => 3, "smallest_rank" => 1, "smallest_rank_grams" => 1780)
    expect(data["seats"][1]).to include("biggest_rank" => 1, "smallest_rank" => 4)
    expect(data["seats"][4]).to include("biggest_rank" => nil, "smallest_rank" => nil)
    report = data["change_logs"].find { |log| log["action"] == "Báo cá / cân cá" }
    expect(report["changes"]).to include(hash_including("label" => "Trọng lượng", "after" => "50 kg"))
    expect(report.to_json).not_to include("request_key", "operation_at")
    before_count = t.weighings.count
    fish = t.weighings.find_by!(seat: 1, weight_grams: 1780)
    put "/giai-dau/#{t.id}/weighings/#{fish.id}.json", params: {
      seat: "1", weight_kg: "1.8", species: "Cá chép", weighed_at: local(fish.weighed_at),
      caught_at: local(fish.caught_at || fish.weighed_at), reason: "Sửa số cân"
    }
    expect(response.status).to eq(200)
    expect(t.weighings.count).to eq(before_count)
    expect(fish.reload.weight_grams).to eq(1800)
  end

  it "explains prize edits and added categories without dumping raw JSON" do
    presenter = SoraeTournaments::AuditPresentation.new([])
    old = [{ "key" => "biggest", "kind" => "biggest", "title" => "Cá lớn", "prize" => "5000000" }]
    new_rows = [{ "key" => "biggest", "kind" => "biggest", "title" => "Cá lớn", "prize" => "7000000" },
                { "key" => "most", "kind" => "most", "title" => "Nhiều cá", "prize" => "3000000" }]
    changes = presenter.award_diff(old.to_json, new_rows.to_json)
    expect(changes).to include(hash_including(label: "Cá lớn – Phần thưởng", before: "5.000.000 đ", after: "7.000.000 đ"))
    expect(changes).to include(hash_including(label: "Thêm hạng mục: Nhiều cá"))
    expect(presenter.scalar("photo_upload_id", 1, 2)).to eq(label: "Ảnh minh chứng", detail: "Đã thay ảnh")
  end
end
