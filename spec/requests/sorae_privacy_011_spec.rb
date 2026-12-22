# frozen_string_literal: true
RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:viewer, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }
  def create_live
    sign_in(admin)
    post "/giai-dau/create.json", params: { tournament: {
      mode: "live", program_kind: "tournament", title: "Giải thử quyền riêng tư", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "45", starts_at: 1.hour.ago.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M"),
      ends_at: 2.hours.from_now.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M"),
      award_mode: "both", rules: "Cân ngay", qualifying_species: "Cá chép",
    } }
    expect(response.status).to eq(201)
    response.parsed_body["id"]
  end
  def set_visibility(id, mode, flags, rotate = false)
    post "/giai-dau/#{id}/privacy.json", params: { mode: mode, fields: flags.to_json, rotate: rotate.to_s }
    expect(response.status).to eq(200)
  end
  it "restricts list, direct ID, slug and link revocation, and refuses external writes" do
    id = create_live
    t = SoraeTournaments::Tournament.find(id)
    flags = SoraeTournaments::Visibility::FIELDS.index_with { false }
    set_visibility(id, "link", flags)
    token = t.reload.share_token
    sign_in(viewer)
    get "/giai-dau/list.json"
    expect(response.parsed_body["items"].map { |i| i["id"] }).not_to include(id)
    get "/giai-dau/#{id}.json"
    expect(response.status).to eq(404)
    get "/giai-dau/#{t.public_slug}.json", params: { access: token }
    expect(response.status).to eq(200)
    expect(response.parsed_body.keys & %w[capacity address history seats awards gifts rules registrations]).to be_empty
    post "/giai-dau/#{id}/privacy.json", params: { access: token, mode: "public", fields: flags.to_json }
    expect(response.status).to eq(403)
    sign_in(admin)
    set_visibility(id, "link", flags, true)
    sign_in(viewer)
    get "/giai-dau/#{id}.json", params: { access: token }
    expect(response.status).to eq(404)
    get "/giai-dau/#{id}.json", params: { access: t.reload.share_token }
    expect(response.status).to eq(200)
  end
  it "deduplicates weigh retries and hides secret gift values" do
    id = create_live
    post "/giai-dau/#{id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
    params = { seat: 1, weight_kg: "4.1", species: "Cá chép", request_key: "test-request-key-1234" }
    2.times do
      post "/giai-dau/#{id}/weighings.json", params: params
      expect(response.status).to eq(200)
    end
    t = SoraeTournaments::Tournament.find(id)
    expect(t.weighings.count).to eq(1)
    post "/giai-dau/#{id}/spontaneous-gift.json", params: { seat: 1, recipient: "Tên riêng", title: "Rung", kind: "secret", value: "SECRET-ABC", public_value: "true", note: "NOTE-ABC" }
    expect(response.status).to eq(200)
    sign_in(viewer)
    get "/giai-dau/#{id}.json"
    expect(response.status).to eq(200)
    expect(response.body).not_to include("SECRET-ABC", "NOTE-ABC", "Tên riêng")
  end
  it "does not let a spectator see full manager data via TV or write seat state" do
    id = create_live
    flags = SoraeTournaments::Visibility::FIELDS.index_with { false }
    set_visibility(id, "public", flags)
    get "/giai-dau/#{id}.json", params: { tv: "true" }
    expect(response.parsed_body["can_manage"]).to eq(false)
    expect(response.parsed_body).not_to have_key("seats")
    sign_in(viewer)
    post "/giai-dau/#{id}/seat-status.json", params: { seat: 1, seat_action: "check_in" }
    expect(response.status).to eq(403)
  end
end
