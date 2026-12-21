# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:owner, :user)
  fab!(:other_owner, :user)
  fab!(:angler, :user)
  fab!(:second_angler, :user)
  fab!(:owner_group) { Fabricate(:group, name: "chu-ho-cau") }

  let(:attrs) do
    {
      title: "Giải thử nghiệm",
      pond_name: "Hồ thử nghiệm",
      address: "Hà Nội",
      fishing_type: "Câu đài",
      starts_at: 2.days.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M"),
      ends_at: 3.days.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M"),
      fee_vnd: "100000",
      capacity: "2",
      rules: "Tính tổng trọng lượng cá.",
      prizes: "Giải nhất",
    }
  end

  before do
    SiteSetting.sorae_giai_dau_bat = true
    SiteSetting.sorae_giai_dau_nhom_chu_ho = owner_group.name
    owner_group.add(owner)
    owner_group.add(other_owner)
  end

  def register_pond(name = "Hồ thử nghiệm")
    post "/giai-dau/ponds.json", params: { pond: { name: name, address: "Hà Nội", description: "Hồ dịch vụ" } }
    expect(response.status).to eq(201)
    response.parsed_body
  end

  def create_tournament(custom = {})
    sign_in(owner)
    pond = register_pond
    post "/giai-dau/create.json", params: { tournament: attrs.merge(custom).merge(pond_id: pond["id"]) }
    expect(response.status).to eq(201)
    response.parsed_body["id"]
  end

  def register_as(user, id)
    sign_in(user)
    post "/giai-dau/#{id}/register.json"
    expect(response.status).to eq(200)
    SoraeTournaments::Registration.find_by!(tournament_id: id, user_id: user.id)
  end

  def decide(id, registration, choice)
    post "/giai-dau/#{id}/registrations/#{registration.id}/decision.json", params: { decision: choice }
  end

  def transition(id, status)
    post "/giai-dau/#{id}/transition.json", params: { target: status }
  end

  it "permits only administrators and the owner group to create" do
    sign_in(angler)
    post "/giai-dau/create.json", params: { tournament: attrs }
    expect(response.status).to eq(403)
    sign_in(admin)
    post "/giai-dau/create.json", params: { tournament: attrs }
    expect(response.status).to eq(422)
    pond = register_pond("Hồ quản trị")
    post "/giai-dau/create.json", params: { tournament: attrs.merge(pond_id: pond["id"]) }
    expect(response.status).to eq(201)
    create_tournament
  end

  it "prevents an unrelated verified owner from managing the tournament" do
    id = create_tournament
    sign_in(other_owner)
    put "/giai-dau/#{id}.json", params: { tournament: attrs }
    expect(response.status).to eq(403)
    post "/giai-dau/#{id}/draw.json"
    expect(response.status).to eq(403)
  end

  it "lists tournaments, prevents duplicate registrations, and keeps pending registrations private" do
    id = create_tournament
    register_as(angler, id)
    post "/giai-dau/#{id}/register.json"
    expect(response.status).to eq(422)
    get "/giai-dau/list.json"
    expect(response.status).to eq(200)
    expect(response.parsed_body["items"].map { |t| t["id"] }).to include(id)
    sign_in(second_angler)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body).not_to have_key("registrations")
  end

  it "enforces capacity and refuses edits after someone registers" do
    id = create_tournament(capacity: "1")
    first = register_as(angler, id)
    second = register_as(second_angler, id)
    sign_in(owner)
    put "/giai-dau/#{id}.json", params: { tournament: attrs }
    expect(response.status).to eq(422)
    decide(id, first, "approved")
    expect(response.status).to eq(200)
    decide(id, second, "approved")
    expect(response.status).to eq(422)
    expect(second.reload.status).to eq("pending")
  end

  it "supports a complete lifecycle, requires scores, and ranks equal scores jointly" do
    id = create_tournament
    first = register_as(angler, id)
    second = register_as(second_angler, id)
    sign_in(owner)
    decide(id, first, "approved")
    expect(response.status).to eq(200)
    decide(id, second, "approved")
    expect(response.status).to eq(200)
    transition(id, "closed")
    expect(response.status).to eq(200)
    transition(id, "running")
    expect(response.status).to eq(422)
    post "/giai-dau/#{id}/draw.json"
    expect(response.status).to eq(200)
    expect([first.reload.seat, second.reload.seat].sort).to eq([1, 2])
    post "/giai-dau/#{id}/draw.json"
    expect(response.status).to eq(422)
    transition(id, "running")
    expect(response.status).to eq(200)
    transition(id, "finished")
    expect(response.status).to eq(422)
    [first, second].each do |r|
      post "/giai-dau/#{id}/registrations/#{r.id}/result.json", params: { weight_grams: "1500", fish_count: "2" }
      expect(response.status).to eq(200)
    end
    sign_in(angler)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["results"]).to eq([])
    sign_in(owner)
    transition(id, "finished")
    expect(response.status).to eq(200)
    sign_in(angler)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["results"].map { |r| r["rank"] }).to eq([1, 1])
    expect(response.parsed_body["status"]).to eq("finished")
  end

  it "rejects invalid dates and out-of-range capacity" do
    sign_in(owner)
    pond = register_pond
    post "/giai-dau/create.json", params: { tournament: attrs.merge(capacity: "501", pond_id: pond["id"]) }
    expect(response.status).to eq(422)
    post "/giai-dau/create.json", params: { tournament: attrs.merge(ends_at: attrs[:starts_at], pond_id: pond["id"]) }
    expect(response.status).to eq(422)
  end

  it "registers a profile, reserves its slug, and lists only its tournaments" do
    sign_in(owner)
    pond = register_pond("Hồ câu Chí Kiên")
    expect(pond["slug"]).to eq("ho-cau-chi-kien")
    post "/giai-dau/create.json", params: { tournament: attrs.merge(pond_id: pond["id"]) }
    expect(response.status).to eq(201)
    id = response.parsed_body["id"]
    expect(response.parsed_body["public_path"]).to eq("/giai-dau/ho-cau-chi-kien/#{id}")
    sign_in(other_owner)
    post "/giai-dau/create.json", params: { tournament: attrs.merge(pond_id: pond["id"]) }
    expect(response.status).to eq(422)
    get "/giai-dau/ho-cau-chi-kien.json"
    expect(response.parsed_body["items"].map { |t| t["id"] }).to eq([id])
    get "/giai-dau/ho-cau-chi-kien/#{id}.json"
    expect(response.status).to eq(200)
    get "/giai-dau/ho-cau-khac/#{id}.json"
    expect(response.status).to eq(404)
  end

  it "allows a member to withdraw and reapply while open" do
    id = create_tournament
    r = register_as(angler, id)
    post "/giai-dau/#{id}/withdraw.json"
    expect(response.status).to eq(200)
    expect(r.reload.status).to eq("withdrawn")
    post "/giai-dau/#{id}/register.json"
    expect(response.status).to eq(200)
    expect(r.reload.status).to eq("pending")
  end
end

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:spectator, :user)

  let(:live_attrs) do
    {
      mode: "live", title: "Săn cá LIVE", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "50", fee_text: "1 ca 5 giờ / 400k\n2 ca 10 giờ / 600k",
      starts_at: 1.hour.ago.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M"),
      ends_at: 1.hour.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M"),
      rules: "Chỉ cá chép từ 1,5 kg.", award_mode: "both",
      qualifying_species: "Cá chép", min_weight_kg: "1.5", one_award_per_seat: "true",
    }
  end

  before { SiteSetting.sorae_giai_dau_bat = true }

  def create_live(overrides = {})
    sign_in(admin)
    post "/giai-dau/ponds.json", params: { pond: { name: "Hồ thử", address: "Hà Nội" } }
    expect(response.status).to eq(201)
    pond_id = response.parsed_body["id"]
    post "/giai-dau/create.json", params: { tournament: live_attrs.merge(overrides).merge(pond_id: pond_id) }
    expect(response.status).to eq(201)
    response.parsed_body["id"]
  end

  def start_live(id)
    post "/giai-dau/#{id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
  end

  def weigh_live(id, seat, weight, fish = "Cá chép", more = {})
    post "/giai-dau/#{id}/weighings.json", params: { seat: seat, weight_kg: weight, species: fish }.merge(more)
  end

  it "supports manual counts and public viewing without registration" do
    id = create_live
    post "/giai-dau/#{id}/live-count.json", params: { manual_count: "30" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/live-count.json", params: { manual_count: "51" }
    expect(response.status).to eq(422)
    sign_in(spectator)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("manual_count", "available_count", "capacity")).to eq([30, 20, 50])
    expect(response.parsed_body["fee_text"]).to include("2 ca 10 giờ / 600k")
    post "/giai-dau/#{id}/register.json"
    expect(response.status).to eq(422)
    post "/giai-dau/#{id}/live-count.json", params: { manual_count: "12" }
    expect(response.status).to eq(403)
  end

  it "ranks the heaviest and smallest eligible fish and supports multiple weighings per seat" do
    id = create_live
    start_live(id)
    [[34, "7.09"], [41, "2.36"], [34, "1.60"], [20, "1.20"]].each do |seat, weight|
      weigh_live(id, seat.to_s, weight)
      expect(response.status).to eq(200)
    end
    weigh_live(id, "12", "8", "Cá trắm")
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    data = response.parsed_body
    expect(data["biggest"].values_at("seat", "weight_grams")).to eq([34, 7090])
    expect(data["smallest"].values_at("seat", "weight_grams")).to eq([41, 2360])
    expect(data.values_at("weigh_count", "eligible_count", "caught_seat_count")).to eq([5, 3, 4])
    expect(data["ranking"].map { |r| r["seat"] }).to eq([34, 41])
    get "/giai-dau/#{id}.json", params: { seat: 34 }
    expect(response.parsed_body["history"].size).to eq(2)
  end

  it "excludes voided catches and locks the event on completion" do
    id = create_live
    start_live(id)
    weigh_live(id, "1", "2.5")
    expect(response.status).to eq(200)
    r = SoraeTournaments::Weighing.find_by!(tournament_id: id)
    post "/giai-dau/#{id}/weighings/#{r.id}/void.json", params: { reason: "Nhập nhầm số ô" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["weigh_count"]).to eq(0)
    post "/giai-dau/#{id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    weigh_live(id, "1", "2.5")
    expect(response.status).to eq(422)
    sign_in(spectator)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["history"]).to eq([])
  end

  it "rejects invalid seats and requires photo evidence when enabled" do
    id = create_live(photo_required: "true")
    start_live(id)
    weigh_live(id, "51", "3")
    expect(response.status).to eq(422)
    weigh_live(id, "1", "3")
    expect(response.status).to eq(422)
    weigh_live(id, "1", "3", "Cá chép", photo_data: "data:image/svg+xml;base64,AAA")
    expect(response.status).to eq(422)
    sign_in(spectator)
    weigh_live(id, "1", "3")
    expect(response.status).to eq(403)
  end

  it "preserves catches and prohibits changing seats within a session" do
    id = create_live
    post "/giai-dau/#{id}/live-count.json", params: { manual_count: "30" }
    expect(response.status).to eq(200)
    old_start = 6.hours.ago.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    old_end = 1.hour.ago.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "1", seat_action: "check_in", angler_label: "Anh Nam", session_starts_at: old_start, session_ends_at: old_end }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "2", seat_action: "check_in" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "1", target_seat: "2", seat_action: "move" }
    expect(response.status).to eq(422)
    post "/giai-dau/#{id}/live-count.json", params: { manual_count: "1" }
    expect(response.status).to eq(422)
    start_live(id)
    weigh_live(id, "1", "7.09", "Cá chép", weigh_note: "Cân tại ô")
    expect(response.status).to eq(200)

    post "/giai-dau/#{id}/seat-status.json", params: { seat: "1", target_seat: "3", seat_action: "move" }
    expect(response.status).to eq(422)
    new_start = Time.current.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    new_end = 5.hours.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "1", target_seat: "3", seat_action: "new_session",
      session_starts_at: new_start, session_ends_at: new_end }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    data = response.parsed_body
    expect(data.values_at("manual_count", "occupied_count", "vacant_count")).to eq([30, 2, 48])
    expect(data["seats"][0].values_at("occupied", "count", "top_rank", "weight_grams")).to eq([false, 1, 1, 7090])
    expect(data["seats"][2].values_at("occupied", "angler_label", "count")).to eq([true, "Anh Nam", 0])
    expect(data["history"][0]["weigh_note"]).to eq("Cân tại ô")
    expect(data["seat_events"].first["action"]).to eq("new_session")

    post "/giai-dau/#{id}/seat-status.json", params: { seat: "3", seat_action: "check_out" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("manual_count", "occupied_count")).to eq([30, 1])
    sign_in(spectator)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["seat_events"]).to eq([])
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "4", seat_action: "check_in" }
    expect(response.status).to eq(403)
  end

  it "can show both top and smallest awards on the same seat without overwriting either" do
    id = create_live(one_award_per_seat: "false")
    start_live(id)
    [[1, "7.09"], [1, "2.36"], [2, "4.52"], [3, "3.30"]].each do |seat, weight|
      weigh_live(id, seat.to_s, weight)
      expect(response.status).to eq(200)
    end
    get "/giai-dau/#{id}.json"
    data = response.parsed_body
    expect(data["seats"].first(3).map { |s| s["top_rank"] }).to eq([1, 2, 3])
    expect(data["seats"][0].values_at("weight_grams", "min_weight_grams", "occupied")).to eq([7090, 2360, false])
    expect(data["smallest"]["seat"]).to eq(1)
  end

  it "raises the booking count when needed and locks occupancy after the event ends" do
    id = create_live
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "2", seat_action: "check_in" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("manual_count", "occupied_count")).to eq([1, 1])
    start_live(id)
    post "/giai-dau/#{id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "2", seat_action: "check_out" }
    expect(response.status).to eq(422)
  end

  it "extends the same seat and allows display corrections after completion" do
    id = create_live
    start_at = 1.hour.ago.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    end_at = 1.hour.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    later = 6.hours.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "5", seat_action: "check_in", session_starts_at: start_at, session_ends_at: end_at }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "5", target_seat: "6", seat_action: "extend_session", session_ends_at: later }
    expect(response.status).to eq(422)
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "5", seat_action: "extend_session", session_ends_at: later }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "5", seat_action: "new_session", target_seat: "6", session_starts_at: end_at, session_ends_at: later }
    expect(response.status).to eq(422)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["seats"][4].values_at("occupied", "session_starts_at", "session_ends_at")).to eq([true, start_at, later])
    start_live(id)
    weigh_live(id, "5", "3.21")
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    put "/giai-dau/#{id}/info.json", params: { tournament: { title: "Tên giải đã sửa", capacity: "1", seat_warning_minutes: "20" } }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("title", "capacity", "seat_warning_minutes", "status")).to eq(["Tên giải đã sửa", 50, 20, "finished"])
    expect(response.parsed_body["biggest"]["weight_grams"]).to eq(3210)
    sign_in(spectator)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["seats"][4]["session_ends_at"]).to be_nil
    post "/giai-dau/#{id}/media.json", params: { kind: "award_photo" }
    expect(response.status).to eq(403)
  end
end
