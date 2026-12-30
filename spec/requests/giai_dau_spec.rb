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

  def create_tournament(custom = {})
    sign_in(owner)
    post "/giai-dau/create.json", params: { tournament: attrs.merge(custom) }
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
    post "/giai-dau/create.json", params: { tournament: attrs.merge(capacity: "501") }
    expect(response.status).to eq(422)
    post "/giai-dau/create.json", params: { tournament: attrs.merge(ends_at: attrs[:starts_at]) }
    expect(response.status).to eq(422)
  end

  it "creates a stable Vietnamese pond-title-date slug without requiring pond registration" do
    custom = { pond_name: "Hồ câu Chí Kiên", title: "Giải câu cá khai trương", starts_at: "2026-12-21T06:00", ends_at: "2026-12-21T18:00" }
    id = create_tournament(custom)
    path = "/giai-dau/ho-cau-chi-kien-giai-cau-ca-khai-truong-21-12-2026"
    expect(response.parsed_body["public_path"]).to eq(path)
    expect(SoraeTournaments::Tournament.find(id).pond_id).to be_present
    get "#{path}.json"
    expect(response.status).to eq(200)
    expect(response.parsed_body["id"]).to eq(id)
    get "/giai-dau/list.json"
    expect(response.parsed_body).not_to have_key("ponds")
    expect(response.parsed_body["items"].map { |t| t["public_path"] }).to include(path)
    put "/giai-dau/#{id}/info.json", params: { tournament: { pond_name: "Hồ đổi tên", title: "Giải đổi tên" } }
    expect(response.status).to eq(200)
    get "#{path}.json"
    expect(response.parsed_body.values_at("title", "pond_name", "public_path")).to eq(["Giải đổi tên", "Hồ đổi tên", path])
    create_tournament(custom)
    expect(response.parsed_body["public_path"]).to eq("#{path}-2")
  end

  it "continues serving legacy numeric and pond-plus-ID detail links" do
    id = create_tournament
    pond = SoraeTournaments::Pond.create!(owner_id: owner.id, name: "Hồ câu Chí Kiên", slug: "ho-cau-chi-kien", address: "Hà Nội")
    SoraeTournaments::Tournament.find(id).update!(pond_id: pond.id)
    get "/giai-dau/#{id}.json"
    path = response.parsed_body["public_path"]
    expect(response.status).to eq(200)
    get "/giai-dau/ho-cau-chi-kien/#{id}.json"
    expect(response.status).to eq(200)
    expect(response.parsed_body["public_path"]).to eq(path)
    get "/giai-dau/ho-cau-khac/#{id}.json"
    expect(response.status).to eq(404)
    get "/giai-dau/ho-cau-chi-kien.json"
    expect(response.status).to eq(200)
    expect(response.parsed_body).to have_key("items")
  end

  it "allows only owners and admins to trash and restore events, hides every detail link and retains related records" do
    id = create_tournament
    path = response.parsed_body["public_path"]
    r = register_as(angler, id)
    pond = SoraeTournaments::Pond.create!(owner_id: owner.id, name: "Hồ Chí Kiên", slug: "ho-cau-chi-kien", address: "Hà Nội")
    event = SoraeTournaments::Tournament.find(id)
    event.update!(pond_id: pond.id)
    sign_in(other_owner)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["can_delete"]).to eq(false)
    delete "/giai-dau/#{id}.json", params: { confirm: "true" }
    expect(response.status).to eq(403)
    sign_in(angler)
    get "/giai-dau/list.json", params: { trash: "true" }
    expect(response.status).to eq(403)
    sign_in(admin)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["can_delete"]).to eq(true)
    delete "/giai-dau/#{id}.json"
    expect(response.status).to eq(422)
    delete "/giai-dau/#{id}.json", params: { confirm: "true" }
    expect(response.status).to eq(200)
    expect(event.reload.deleted_at).to be_present
    expect(event.deleted_by_id).to eq(admin.id)
    expect(r.reload.tournament_id).to eq(id)
    get "/giai-dau/list.json"
    expect(response.parsed_body["items"].map { |row| row["id"] }).not_to include(id)
    get "#{path}.json"
    expect(response.status).to eq(404)
    get "/giai-dau/#{id}.json"
    expect(response.status).to eq(404)
    get "/giai-dau/ho-cau-chi-kien/#{id}.json"
    expect(response.status).to eq(404)
    put "/giai-dau/#{id}/info.json", params: { tournament: { title: "Đổi tên" } }
    expect(response.status).to eq(404)
    get "/giai-dau/list.json", params: { trash: "true" }
    expect(response.status).to eq(200)
    expect(response.parsed_body["items"].map { |row| row["id"] }).to include(id)
    expect(response.parsed_body["trash"]).to eq(true)
    sign_in(other_owner)
    get "/giai-dau/list.json", params: { trash: "true" }
    expect(response.status).to eq(200)
    expect(response.parsed_body["items"].map { |row| row["id"] }).not_to include(id)
    post "/giai-dau/#{id}/restore.json"
    expect(response.status).to eq(403)
    sign_in(owner)
    get "/giai-dau/list.json", params: { trash: "true" }
    expect(response.parsed_body["items"].map { |row| row["id"] }).to include(id)
    post "/giai-dau/#{id}/restore.json"
    expect(response.status).to eq(200)
    expect(event.reload.deleted_at).to be_nil
    get "#{path}.json"
    expect(response.status).to eq(200)
    expect(response.parsed_body["public_path"]).to eq(path)
    expect(r.reload.tournament_id).to eq(id)
    sign_in(owner)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["can_edit"]).to eq(true)
    expect(response.parsed_body["can_delete"]).to eq(true)
    delete "/giai-dau/#{id}.json", params: { confirm: "true" }
    expect(response.status).to eq(200)
    expect(event.reload.deleted_by_id).to eq(owner.id)
    sign_in(admin)
    post "/giai-dau/#{id}/restore.json"
    expect(response.status).to eq(200)
  end

  it "lets a registered-event owner edit running information without changing the registration or score" do
    id = create_tournament
    r = register_as(angler, id)
    sign_in(owner)
    decide(id, r, "approved")
    transition(id, "closed")
    post "/giai-dau/#{id}/draw.json"
    transition(id, "running")
    post "/giai-dau/#{id}/registrations/#{r.id}/result.json", params: { weight_grams: "3200", fish_count: "3" }
    expect(response.status).to eq(200)
    put "/giai-dau/#{id}/info.json", params: { tournament: { title: "Giải đã cập nhật", capacity: "4", ends_at: attrs[:ends_at] } }
    expect(response.status).to eq(200)
    expect(r.reload.weight_grams).to eq(3200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("title", "capacity", "can_edit_full", "can_edit_schedule", "status")).to eq(["Giải đã cập nhật", 4, false, true, "running"])
    sign_in(other_owner)
    put "/giai-dau/#{id}/info.json", params: { tournament: { title: "Không có quyền" } }
    expect(response.status).to eq(403)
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
    post "/giai-dau/create.json", params: { tournament: live_attrs.merge(overrides) }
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

  it "updates a running LIVE schedule and capacity without excluding weighed fish or recorded seats" do
    id = create_live
    start_live(id)
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "20", seat_action: "check_in" }
    expect(response.status).to eq(200)
    weigh_live(id, "30", "3.5")
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    path = response.parsed_body["public_path"]
    expect(response.parsed_body.values_at("can_edit", "can_edit_full", "can_edit_schedule")).to eq([true, false, true])
    new_end = 3.hours.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    put "/giai-dau/#{id}/info.json", params: { tournament: { title: "LIVE cập nhật", ends_at: new_end, capacity: "60" } }
    expect(response.status).to eq(200)
    get "#{path}.json"
    expect(response.parsed_body.values_at("title", "ends_at", "capacity", "weigh_count")).to eq(["LIVE cập nhật", new_end, 60, 1])
    expect(response.parsed_body["biggest"]["weight_grams"]).to eq(3500)
    put "/giai-dau/#{id}/info.json", params: { tournament: { capacity: "29" } }
    expect(response.status).to eq(422)
    too_late = 30.minutes.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    put "/giai-dau/#{id}/info.json", params: { tournament: { starts_at: too_late } }
    expect(response.status).to eq(200)
    get "#{path}.json"
    expect(response.parsed_body.values_at("eligible_count", "weigh_count")).to eq([0, 1])
    put "/giai-dau/#{id}/info.json", params: { tournament: { starts_at: live_attrs[:starts_at] } }
    expect(response.status).to eq(200)
    too_early = 30.minutes.ago.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    put "/giai-dau/#{id}/info.json", params: { tournament: { ends_at: too_early } }
    expect(response.status).to eq(200)
    get "#{path}.json"
    expect(response.parsed_body.values_at("eligible_count", "weigh_count")).to eq([0, 1])
    put "/giai-dau/#{id}/info.json", params: { tournament: { ends_at: new_end } }
    expect(response.status).to eq(200)
    delete "/giai-dau/#{id}.json", params: { confirm: "true" }
    expect(response.status).to eq(200)
    expect(SoraeTournaments::Weighing.where(tournament_id: id).count).to eq(1)
    get "#{path}.json"
    expect(response.status).to eq(404)
    post "/giai-dau/#{id}/restore.json"
    expect(response.status).to eq(200)
    get "#{path}.json"
    expect(response.parsed_body.values_at("status", "weigh_count", "capacity")).to eq(["running", 1, 60])
  end

  it "formats old award audit snapshots without exposing technical tokens or changing stored history" do
    id = create_live
    t = SoraeTournaments::Tournament.find(id)
    log = t.change_logs.create!(action: "Xác nhận / sửa kết quả hạng mục", actor_id: owner.id,
      before_data: { "biggest" => { "token" => "old-secret-key", "result" => { "seat" => 2, "weight_grams" => 2500 } } },
      after_data: { "biggest" => { "token" => "new-secret-key", "result" => { "seat" => 3, "weight_grams" => 4500, "confirmed_at" => "2026-12-28T03:20:00Z", "confirmed_by_id" => owner.id } }, "request_key" => "private-request-key" })
    get "/giai-dau/#{id}.json"
    expect(response.status).to eq(200)
    row = response.parsed_body["change_logs"].find { |entry| entry["id"] == log.id }
    expect(row["changes"].first["label"]).to eq("Cá to nhất")
    expect(row["changes"].first["before"]).to include("Ô câu: 2", "2,5 kg")
    expect(row["changes"].first["after"]).to include("Ô câu: 3", "4,5 kg", "10:20")
    expect(row.to_json).not_to include("new-secret-key", "old-secret-key", "private-request-key", "confirmed_by_id")
    expect(log.reload.after_data["biggest"]["token"]).to eq("new-secret-key")
    sign_in(spectator)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["change_logs"]).to eq([])
  end

  it "supports correction, schedule edits and reopening a finished event with change history" do
    id = create_live
    start_live(id)
    weigh_live(id, "2", "3.5")
    expect(response.status).to eq(200)
    r = SoraeTournaments::Weighing.find_by!(tournament_id: id)
    post "/giai-dau/#{id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    new_end = 2.hours.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
    put "/giai-dau/#{id}/info.json", params: { tournament: { ends_at: new_end, capacity: "51" } }
    expect(response.status).to eq(200)
    payload = { seat: "3", weight_kg: "4.25", species: "Cá chép",
      weighed_at: r.weighed_at.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M"), reason: "Cân đã nhập nhầm" }
    put "/giai-dau/#{id}/weighings/#{r.id}.json", params: payload
    expect(response.status).to eq(200)
    expect(r.reload.weight_grams).to eq(4250)
    get "/giai-dau/#{id}.json"
    # Published results stay fixed until a manager explicitly confirms the corrected result.
    expect(response.parsed_body["biggest"]["seat"]).to eq(2)
    award = response.parsed_body["awards"].find { |a| a["kind"] == "biggest" }
    post "/giai-dau/#{id}/manual-award.json", params: { award_key: award["key"], candidate_token: award["candidate_token"], operation: "confirm" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["biggest"]["seat"]).to eq(3)
    expect(response.parsed_body["change_logs"].any? { |log| log["reason"] == "Cân đã nhập nhầm" }).to eq(true)
    sign_in(spectator)
    put "/giai-dau/#{id}/weighings/#{r.id}.json", params: payload
    expect(response.status).to eq(403)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["change_logs"]).to eq([])
    sign_in(admin)
    post "/giai-dau/#{id}/transition.json", params: { target: "reopened", reason: "Thi đấu thêm ca" }
    expect(response.status).to eq(200)
    weigh_live(id, "4", "5", "Cá chép", caught_at: 1.minute.ago.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M"), late_confirm: "true")
    expect(response.status).to eq(200)
  end

  it "stores safe formatted rules, preserves plain legacy rules, and rejects foreign or invalid images" do
    blocks = [{ type: "text", text: "Điều lệ mới", size: "headline", color: "red", bold: true, align: "center" }]
    id = create_live(rules: "Điều lệ mới", rules_editor_json: blocks.to_json)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["rules_blocks"].first.values_at("text", "size", "color", "bold")).to eq(["Điều lệ mới", "headline", "red", true])
    malformed = blocks + [{ type: "image", media_id: -1 }]
    put "/giai-dau/#{id}/info.json", params: { tournament: { rules: "Điều lệ mới", rules_editor_json: malformed.to_json } }
    expect(response.status).to eq(422)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["rules_blocks"].length).to eq(1)
    put "/giai-dau/#{id}/info.json", params: { tournament: { rules: "Văn bản cũ" } }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["rules"]).to eq("Văn bản cũ")
    expect(response.parsed_body["rules_blocks"]).to be_nil
  end

  it "validates prize-photo keys and restricts uploading to the event manager" do
    id = create_live
    post "/giai-dau/#{id}/media.json", params: { kind: "prize_photo", award_key: "nonexistent" }
    expect(response.status).to eq(422)
    post "/giai-dau/#{id}/media.json", params: { kind: "prize_photo", award_key: "biggest" }
    expect(response.status).to eq(422)
    sign_in(spectator)
    post "/giai-dau/#{id}/media.json", params: { kind: "prize_photo", award_key: "biggest" }
    expect(response.status).to eq(403)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["awards"].all? { |award| award["prize_photo"].nil? }).to eq(true)
  end

  it "updates only an album caption, preserves its original upload and denies spectators" do
    id = create_live
    t = SoraeTournaments::Tournament.find(id)
    upload = Fabricate(:upload)
    item = t.media_items.create!(kind:"award_photo",upload:upload,caption:"Cũ",created_by_id:admin.id)
    prize = t.media_items.create!(kind:"prize_photo",award_key:"biggest",upload:upload,created_by_id:admin.id)
    patch "/giai-dau/#{id}/media/#{item.id}.json", params:{caption:"  Ảnh trao giải mới  "}
    expect(response.status).to eq(200)
    expect(item.reload).to have_attributes(caption:"Ảnh trao giải mới",upload_id:upload.id)
    patch "/giai-dau/#{id}/media/#{item.id}.json", params:{caption:"x"*201}
    expect(response.status).to eq(422)
    patch "/giai-dau/#{id}/media/#{prize.id}.json", params:{caption:"Không sửa nhầm"}
    expect(response.status).to eq(404)
    sign_in(spectator)
    patch "/giai-dau/#{id}/media/#{item.id}.json", params:{caption:"Không được phép"}
    expect(response.status).to eq(403)
    expect(item.reload.caption).to eq("Ảnh trao giải mới")
    expect(prize.reload.caption).to be_nil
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
    post "/giai-dau/#{id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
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
    post "/giai-dau/#{id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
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
    post "/giai-dau/#{id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    put "/giai-dau/#{id}/info.json", params: { tournament: { capacity: "1" } }
    expect(response.status).to eq(422)
    put "/giai-dau/#{id}/info.json", params: { tournament: { title: "Tên giải đã sửa", seat_warning_minutes: "20" } }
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

  it "supports multiple award categories and separately confirmed manual winners" do
    categories = [
      { key: "biggest", kind: "biggest", prize: "1 triệu" },
      { key: "smallest", kind: "smallest", prize: "500k" },
      { key: "most", kind: "most", prize: "2 ca", species_scope: "common", min_weight_grams: nil },
      { key: "encourage", kind: "encouragement", title: "Giải khuyến khích", prize: "1 ca", criteria: "Do chủ hồ xác nhận" },
      { key: "custom-1", kind: "custom", title: "Cá lên đầu tiên", prize: "Quà lưu niệm", criteria: "Trọng tài xác nhận" },
    ]
    id = create_live(award_categories_json: categories.to_json)
    start_live(id)
    [[1, "9"], [1, "7"], [1, "6"], [2, "1.5"], [3, "3"], [3, "4"], [4, "3"], [4, "1.0"]].each do |seat, weight|
      weigh_live(id, seat.to_s, weight)
      expect(response.status).to eq(200)
    end
    weigh_live(id, "4", "3", "Cá trắm")
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    data = response.parsed_body
    expect(data["award_categories"].length).to eq(5)
    expect(data["biggest"]["seat"]).to eq(1)
    expect(data["smallest"]["seat"]).to eq(2)
    expect(data["count_ranking"].map { |r| [r["seat"], r["fish_count"]] }).to eq([[1,3],[3,2],[2,1],[4,1]])
    expect(data["most"].values_at("seat", "fish_count")).to eq([3,2])
    expect(data["seats"][2]["most_winner"]).to eq(true)

    post "/giai-dau/#{id}/manual-award.json", params: { award_key: "encourage", seat: "4" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/manual-award.json", params: { award_key: "encourage", seat: "1" }
    expect(response.status).to eq(422)
    post "/giai-dau/#{id}/manual-award.json", params: { award_key: "encourage", seat: "4", recipient: "Anh Nam", note: "Nhà hồ xác nhận" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/manual-award.json", params: { award_key: "custom-1", seat: "4" }
    expect(response.status).to eq(422)
    post "/giai-dau/#{id}/manual-award.json", params: { award_key: "custom-1", seat: "5", note: "Giải phụ" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    awards = response.parsed_body["awards"].index_by { |a| a["key"] }
    expect(awards["encourage"]["result"].values_at("seat", "recipient")).to eq([4, "Anh Nam"])
    expect(awards["custom-1"]["result"]["seat"]).to eq(5)
    expect(awards["custom-1"]["result"]).not_to have_key("confirmed_by_id")

    # After finalizing, prize wording may be corrected but scoring categories cannot change.
    configured = response.parsed_body["award_categories"]
    configured[0]["prize"] = "Phần thưởng đã đính chính"
    put "/giai-dau/#{id}/info.json", params: { tournament: { award_categories_json: configured.to_json } }
    expect(response.status).to eq(200)
    put "/giai-dau/#{id}/info.json", params: { tournament: { award_categories_json: configured.drop(1).to_json } }
    expect(response.status).to eq(422)

    sign_in(spectator)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["awards"].find { |a| a["key"] == "encourage" }["result"]["seat"]).to eq(4)
    post "/giai-dau/#{id}/manual-award.json", params: { award_key: "encourage", seat: "7" }
    expect(response.status).to eq(403)
  end

  it "supports a count-only event, excludes voided catches and allows multiple wins when configured" do
    categories = [
      { key: "most", kind: "most", prize: "2 ca", species_scope: "common", min_weight_grams: nil },
      { key: "custom", kind: "custom", title: "Giải phụ", prize: "Quà" },
    ]
    id = create_live(award_categories_json: categories.to_json, one_award_per_seat: "false")
    start_live(id)
    [[8, "3"], [8, "4"], [9, "6"], [9, "5"]].each do |seat, weight|
      weigh_live(id, seat.to_s, weight)
      expect(response.status).to eq(200)
    end
    last = SoraeTournaments::Weighing.where(tournament_id: id, seat: 9).order(:id).last
    post "/giai-dau/#{id}/weighings/#{last.id}/void.json", params: { reason: "Cân trùng" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("show_biggest", "show_smallest", "show_most")).to eq([false,false,true])
    expect(response.parsed_body["most"].values_at("seat","fish_count")).to eq([8,2])
    post "/giai-dau/#{id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/manual-award.json", params: { award_key: "custom", seat: "8" }
    expect(response.status).to eq(200)
  end

  it "rejects an invalid award configuration" do
    sign_in(admin)
    [
      "not JSON",
      [].to_json,
      [{ key: "m1", kind: "most" }, { key: "m2", kind: "most" }].to_json,
      [{ key: "x", kind: "custom", title: "" }].to_json
    ].each do |invalid|
      post "/giai-dau/create.json", params: { tournament: live_attrs.merge(award_categories_json: invalid) }
      expect(response.status).to eq(422)
    end
  end

  it "separates cutoff, delayed weighing and publication, rejecting fish caught after cutoff" do
    local = ->(time) { time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M") }
    stop = 30.minutes.ago
    id = create_live(starts_at: local.call(2.hours.ago), ends_at: local.call(stop))
    start_live(id)
    post "/giai-dau/#{id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(422)
    post "/giai-dau/#{id}/transition.json", params: { target: "settling" }
    expect(response.status).to eq(200)
    weigh_live(id, "34", "9", "Cá chép", caught_at: local.call(stop - 2.minutes), weighed_at: local.call(stop + 15.minutes))
    expect(response.status).to eq(422)
    weigh_live(id, "34", "9", "Cá chép", caught_at: local.call(stop - 2.minutes), weighed_at: local.call(stop + 15.minutes), late_confirm: "true")
    expect(response.status).to eq(200)
    weigh_live(id, "35", "10", "Cá chép", caught_at: local.call(stop + 1.minute), weighed_at: local.call(stop + 15.minutes), late_confirm: "true")
    expect(response.status).to eq(422)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("status", "weigh_count")).to eq(["settling", 1])
    expect(response.parsed_body["biggest"].values_at("seat", "weight_grams")).to eq([34, 9000])
    post "/giai-dau/#{id}/transition.json", params: { target: "finished" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["status"]).to eq("finished")
  end

  it "keeps reservations private and copies only reusable tournament settings" do
    id = create_live
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "6", seat_action: "reserve", reservation_name: "Tên riêng", reservation_note: "Ghi chú riêng" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{id}/live-count.json", params: { manual_count: "0" }
    expect(response.status).to eq(422)
    get "/giai-dau/#{id}.json"
    data = response.parsed_body
    expect(data.values_at("manual_count", "reserved_count", "occupied_count")).to eq([1, 1, 0])
    sign_in(spectator)
    get "/giai-dau/#{id}.json"
    public_data = response.parsed_body
    expect(public_data["seats"][5]["reserved"]).to eq(true)
    expect(public_data["seats"][5]["reservation_name"]).to be_nil
    expect(public_data["seats"][5]["reservation_note"]).to be_nil
    sign_in(admin)
    post "/giai-dau/#{id}/seat-status.json", params: { seat: "6", seat_action: "check_in" }
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body.values_at("manual_count", "reserved_count", "occupied_count")).to eq([1, 0, 1])
    post "/giai-dau/#{id}/copy.json", params: { title: "Săn cá mới", starts_at: live_attrs[:starts_at], ends_at: live_attrs[:ends_at] }
    expect(response.status).to eq(201)
    clone = response.parsed_body["id"]
    expect(clone).not_to eq(id)
    get "/giai-dau/#{clone}.json"
    expect(response.parsed_body.values_at("status", "manual_count", "reserved_count", "occupied_count", "weigh_count")).to eq(["open", 0, 0, 0, 0])
    expect(response.parsed_body["rules"]).to eq(live_attrs[:rules])
  end

  it "scores per species and nearest target separately, and publishes manual total and time awards" do
    categories = [
      { key: "carp", kind: "biggest", species: "Cá chép", title: "Chép lớn" },
      { key: "grass", kind: "biggest", species: "Cá trắm", title: "Trắm lớn" },
      { key: "total", kind: "total" },
      { key: "near", kind: "nearest", target_grams: 4000 },
      { key: "first", kind: "first" },
      { key: "last", kind: "last" },
    ]
    id = create_live(award_categories_json: categories.to_json, qualifying_species: "", one_award_per_seat: "false")
    start_live(id)
    local = ->(minutes) { minutes.minutes.ago.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M") }
    [[1,"5","Cá chép",10],[2,"9","Cá trắm",9],[1,"7","Cá chép",8],[3,"4.1","Cá chép",7]].each do |seat,weight,species,minutes|
      weigh_live(id, seat.to_s, weight, species, caught_at: local.call(minutes))
      expect(response.status).to eq(200)
    end
    get "/giai-dau/#{id}.json"
    awards = response.parsed_body["awards"].index_by { |a| a["key"] }
    expect(awards["carp"]["result"]["seat"]).to eq(1)
    expect(awards["grass"]["result"]["seat"]).to eq(2)
    expect(awards["near"]["result"]["seat"]).to eq(3)
    %w[total first last].each { |key| expect(awards[key]["result"]).to be_nil }
    [{ award_key: "total", seat: "1", weight_kg: "12" }, { award_key: "first", seat: "1" }, { award_key: "last", seat: "3" }].each do |payload|
      post "/giai-dau/#{id}/manual-award.json", params: payload
      expect(response.status).to eq(200)
    end
    get "/giai-dau/#{id}.json"
    awards = response.parsed_body["awards"].index_by { |a| a["key"] }
    expect(awards["total"]["result"]["weight_grams"]).to eq(12000)
    expect(awards["first"]["result"]["seat"]).to eq(1)
    expect(awards["last"]["result"]["seat"]).to eq(3)
  end

  it "allocates limited gifts without rankings and protects delivered gifts from reassignment" do
    id = create_live(program_kind: "event")
    post "/giai-dau/#{id}/gift-program.json", params: {title: "Rung sáng", reward: "Một phần quà", starts_at: live_attrs[:starts_at], ends_at: live_attrs[:ends_at], stock: "1"}
    expect(response.status).to eq(200)
    start_live(id)
    weigh_live(id, "2", "4")
    expect(response.status).to eq(200)
    weigh_live(id, "3", "5")
    expect(response.status).to eq(200)
    get "/giai-dau/#{id}.json"
    data = response.parsed_body
    expect(data["awards"]).to eq([])
    expect(data["ranking"]).to eq([])
    gift = data["gifts"].first
    expect(gift.values_at("allocated", "remaining")).to eq([1, 0])
    post "/giai-dau/#{id}/gift-deliver.json", params: {gift_id: gift["id"], grant_id: gift["grants"].first["id"], operation: "deliver"}
    expect(response.status).to eq(200)
    sign_in(spectator)
    post "/giai-dau/#{id}/gift-program.json", params: {title: "Không được phép"}
    expect(response.status).to eq(403)
    get "/giai-dau/#{id}.json"
    expect(response.parsed_body["gifts"].first["delivered"]).to eq(1)
  end

end
