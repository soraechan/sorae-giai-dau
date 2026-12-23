# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:viewer, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }

  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end

  def create_program(kind: "event", categories: nil)
    sign_in(admin)
    attrs = { mode: "live", program_kind: kind, recording_mode: "flexible", title: "Thử bản 019",
      pond_name: "Hồ thử", address: "Hà Nội", fishing_type: "Câu đài", capacity: "45",
      starts_at: local(3.hours.ago), ends_at: local(1.hour.ago), rules: "**Nội quy**",
      rules_markdown: "true", prizes: "**Giải thưởng đặc biệt**", prizes_markdown: "true" }
    attrs[:award_categories_json] = categories.to_json if categories
    post "/giai-dau/create.json", params: { tournament: attrs }
    expect(response.status).to eq(201)
    SoraeTournaments::Tournament.find(response.parsed_body["id"])
  end

  def start(t)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "settling" }
    expect(response.status).to eq(200)
  end

  def gift(t, starts_at:, ends_at:, stock:)
    post "/giai-dau/#{t.id}/gift-program.json", params: { title: "Tặng quà", reward: "1 gà",
      starts_at: local(starts_at), ends_at: local(ends_at), stock: stock, min_weight_kg: "0", stackable: "true" }
    expect(response.status).to eq(200)
    t.gift_programs.order(:id).last
  end

  it "attests a late batch without inventing a timestamp, respects stock, and deduplicates" do
    t = create_program
    full = gift(t, starts_at: t.starts_at, ends_at: t.ends_at, stock: 2)
    narrow = gift(t, starts_at: t.starts_at + 30.minutes, ends_at: t.ends_at - 30.minutes, stock: 20)
    start(t)
    params = { seat: "5", fish_quantity: "3", request_key: "release019-late-123456" }
    post "/giai-dau/#{t.id}/weighings.json", params: params
    expect(response.status).to eq(422)
    2.times do
      post "/giai-dau/#{t.id}/weighings.json", params: params.merge(late_confirm: "true")
      expect(response.status).to eq(200)
    end
    expect(t.weighings.count).to eq(3)
    expect(t.weighings.pluck(:caught_at)).to eq([nil,nil,nil])
    expect(t.weighings.first.catch_confirmed_from).to eq(t.starts_at)
    expect(full.grants.count).to eq(2)
    expect(narrow.grants.count).to eq(0)
    # Another report specifically attests the narrower gift window.
    post "/giai-dau/#{t.id}/weighings.json", params: { seat: "6", fish_quantity: "1",
      late_confirm: "true", catch_gift_id: narrow.id, request_key: "release019-narrow-12345" }
    expect(response.status).to eq(200)
    expect(narrow.grants.count).to eq(1)
    fish = t.weighings.order(:id).last
    put "/giai-dau/#{t.id}/weighings/#{fish.id}.json", params: { seat: "6", weight_kg: "3",
      reason: "Bổ sung trọng lượng", species: fish.species, weighed_at: local(fish.weighed_at) }
    expect(response.status).to eq(200)
    expect(fish.reload.catch_confirmed_from).to eq(narrow.starts_at)
    expect(narrow.grants.count).to eq(1)
    expect(t.weighings.count).to eq(4)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["history"].first["catch_time_confirmed"]).to eq(true)
    expect(response.parsed_body["history"].first["caught_at"]).to be_nil
    expect(response.parsed_body["history"].first["catch_window_label"]).to be_present
    sign_in(viewer)
    post "/giai-dau/#{t.id}/weighings.json", params: params.merge(late_confirm: "true", request_key: "release019-foreign-123")
    expect(response.status).to eq(403)
  end

  it "accepts late confirmation for manual first/last awards and rejects catches outside the interval" do
    t = create_program(kind: "tournament", categories: [{ key: "last", kind: "last" }])
    start(t)
    post "/giai-dau/#{t.id}/weighings.json", params: { seat: "5", late_confirm: "true" }
    expect(response.status).to eq(200)
    expect(t.weighings.last.confirmed_window?).to eq(true)
    post "/giai-dau/#{t.id}/weighings.json", params: { seat: "5", late_confirm: "true", caught_at: local(t.ends_at + 1.minute) }
    expect(response.status).to eq(422)
    post "/giai-dau/#{t.id}/weighings.json", params: { seat: "5", late_confirm: "true", caught_at: local(t.ends_at - 2.minutes) }
    expect(response.status).to eq(200)
    expect(t.weighings.last.caught_at).to eq(t.ends_at - 2.minutes)
  end

  it "cooks prize markdown, filters both raw and rendered prize fields, and restricts image upload" do
    t = create_program(kind: "tournament")
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["prizes_html"]).to include("<strong>Giải thưởng đặc biệt</strong>")
    flags = SoraeTournaments::Visibility::FIELDS.index_with { true }.merge("awards" => false, "photos" => false)
    post "/giai-dau/#{t.id}/privacy.json", params: { mode: "public", fields: flags.to_json }
    expect(response.status).to eq(200)
    sign_in(viewer)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body.keys & %w[prizes prizes_html prizes_markdown]).to be_empty
    post "/giai-dau/editor-image.json", params: { photo_data: "invalid" }
    expect(response.status).to eq(403)
  end
end
