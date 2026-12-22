# frozen_string_literal: true
RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:viewer, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }
  def make_event(owner: admin, title:, status: "open", mode: "public", flags: nil)
    SoraeTournaments::Tournament.create!(
      owner_id: owner.id, title: title, pond_name: "Hồ Directory ABC", address: "Địa chỉ ABC",
      fishing_type: "Câu đài", capacity: 45, mode: "live", program_kind: "tournament",
      starts_at: 1.hour.ago, ends_at: 2.hours.from_now, rules: "Cân ngay",
      status: status, visibility_mode: mode, visibility_fields: flags
    )
  end
  def list(**params)
    get "/giai-dau/list.json", params: params
    expect(response.status).to eq(200)
    response.parsed_body
  end
  it "filters by owner_id resolved from username, and excludes private/deleted/hidden identity from public counts" do
    shown = make_event(title: "Công khai")
    make_event(title: "Riêng tư", mode: "private")
    make_event(title: "Chỉ liên kết", mode: "link")
    make_event(title: "Ẩn tác giả", flags: SoraeTournaments::Visibility::FIELDS.index_with { |f| f != "identity" })
    make_event(title: "Đã xóa").update!(deleted_at: Time.current)
    sign_in(viewer)
    data = list(owner: admin.username)
    expect(data["items"].map { |r| r["id"] }).to eq([shown.id])
    expect(data["totals"].values.sum).to eq(1)
    expect(data.dig("author", "username")).to eq(admin.username)
    expect(data["items"].first.dig("owner_info", "path")).to include("/giai-dau?owner=")
    hidden = list(q: "Ẩn tác giả")["items"].first
    expect(hidden).not_to have_key("owner_info")
    expect(hidden).not_to have_key("owner")
    expect(list(q: admin.username)["items"].map { |r| r["id"] }).to eq([shown.id])
  end
  it "applies ordering, time/status filters, day validation and mine without allowing external access" do
    upcoming = make_event(title: "Sắp tới")
    running = make_event(title: "Đang câu", status: "running")
    done = make_event(title: "Xong", status: "finished")
    secret = make_event(title: "Nội bộ", mode: "private")
    sign_in(viewer)
    expect(list["items"].map { |r| r["id"] }).to eq([running.id, upcoming.id, done.id])
    expect(list(status: "running")["items"].map { |r| r["id"] }).to eq([running.id])
    expect(list(mine: "true")["items"]).to be_empty
    get "/giai-dau/list.json", params: { day: "2026-99-99" }
    expect(response.status).to eq(422)
    sign_in(admin)
    expect(list(mine: "true")["items"].map { |r| r["id"] }).to include(secret.id)
  end
  it "keeps new list preview fields behind privacy settings and TV owner metadata hidden" do
    flags = SoraeTournaments::Visibility::FIELDS.index_with { false }
    t = make_event(title: "Ẩn dữ liệu", flags: flags, status: "running")
    sign_in(viewer)
    row = list(q: t.title)["items"].first
    expect(row.keys & %w[owner owner_info preview_awards preview_gift weigh_count occupied_count]).to be_empty
    expect(row["event_logo"]).to be_nil
    expect(row["pond_logo"]).to be_nil
    get "/giai-dau/#{t.id}.json", params: { tv: "true" }
    expect(response.parsed_body).not_to have_key("owner_info")
  end
end
