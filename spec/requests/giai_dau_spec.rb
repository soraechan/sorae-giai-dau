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
