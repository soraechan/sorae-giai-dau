# frozen_string_literal: true

RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:operator_user, :user)
  fab!(:viewer, :user)
  before { SiteSetting.sorae_giai_dau_bat = true }

  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end

  def create_running
    sign_in(admin)
    post "/giai-dau/create.json", params: { tournament: {
      mode: "live", program_kind: "tournament", recording_mode: "flexible",
      title: "Bổ sung ô 026", pond_name: "Hồ thử", address: "Hà Nội",
      fishing_type: "Câu đài", capacity: "80",
      starts_at: local(2.hours.ago), ends_at: local(2.hours.from_now),
      rules: "## Nội quy\n\n* Điều 1\n* Điều 2", rules_markdown: "true",
      award_categories_json: [{ key: "most", kind: "most", species_scope: "all", min_weight_grams: 0 }].to_json,
    } }
    expect(response.status).to eq(201)
    t = SoraeTournaments::Tournament.find(response.parsed_body["id"])
    post "/giai-dau/#{t.id}/transition.json", params: { target: "running" }
    expect(response.status).to eq(200)
    t.reload
  end

  def settle(t)
    post "/giai-dau/#{t.id}/transition.json", params: { target: "settling", early_confirm: "true" }
    expect(response.status).to eq(200)
    t.reload
  end

  def supplement(t, **fields)
    post "/giai-dau/#{t.id}/seat-status.json", params: {
      seat: "5", seat_action: "supplement", participation_confirm: "true",
    }.merge(fields)
  end

  def report(t, **fields)
    post "/giai-dau/#{t.id}/weighings.json", params: {
      seat: "6", request_key: SecureRandom.uuid, late_report: "true",
      late_confirm: "true", fish_quantity: "2",
    }.merge(fields)
  end

  it "records historical participation without inventing a time or active session and deduplicates a repeated save" do
    t = create_running
    supplement(t)
    expect(response.status).to eq(422)
    settle(t)
    supplement(t, participation_confirm: "false")
    expect(response.status).to eq(422)
    supplement(t, session_starts_at: local(3.hours.ago))
    expect(response.status).to eq(422)
    supplement(t, angler_label: "Anh Nam")
    expect(response.status).to eq(200)
    event = t.seat_events.find_by!(seat: 5, action: "supplement")
    expect(event).to have_attributes(angler_label: "Anh Nam", actor_id: admin.id, session_starts_at: nil, session_ends_at: nil)
    expect(t.reload.manual_count).to eq(1)
    expect(t.seat_assignments.occupied.count).to eq(0)
    supplement(t, angler_label: "Anh Nam")
    expect(response.status).to eq(200)
    expect(t.seat_events.where(action: "supplement").count).to eq(1)
    expect(t.reload.manual_count).to eq(1)
    supplement(t, angler_label: "Người khác")
    expect(response.status).to eq(422)
    get "/giai-dau/#{t.id}.json"
    expect(response.parsed_body["seats"].find { |row| row["number"] == 5 }).to include("supplemented" => true, "occupied" => false, "session_starts_iso" => nil)
  end

  it "counts a recorded reservation once and preserves a larger manually entered total" do
    t = create_running
    post "/giai-dau/#{t.id}/seat-status.json", params: { seat: "5", seat_action: "reserve", reservation_name: "Tên riêng" }
    expect(response.status).to eq(200)
    t.update!(manual_count: 20)
    settle(t)
    supplement(t, session_starts_at: local(1.hour.ago))
    expect(response.status).to eq(200)
    expect(t.reload.manual_count).to eq(20)
    expect(t.seat_assignments.find_by!(seat: 5)).to have_attributes(reserved: true, occupied: false, reservation_name: "Tên riêng")
    expect(t.seat_events.find_by!(seat: 5, action: "supplement").session_starts_at).to be_present
  end

  it "supports co-operators but refuses ordinary members and refuses new supplementary operations after publication" do
    t = create_running
    post "/giai-dau/#{t.id}/operators.json", params: { username: operator_user.username }
    expect(response.status).to eq(200)
    settle(t)
    sign_in(viewer)
    supplement(t)
    expect(response.status).to eq(403)
    report(t, quick_supplement: "true", quick_participation_confirm: "true")
    expect(response.status).to eq(403)
    sign_in(operator_user)
    supplement(t)
    expect(response.status).to eq(200)
    expect(t.seat_events.find_by!(action: "supplement").actor_id).to eq(operator_user.id)
    delete "/giai-dau/#{t.id}.json"
    expect(response.status).to eq(403)
    t.update!(status: "finished", published_at: Time.current)
    supplement(t, seat: "6")
    expect(response.status).to eq(422)
    report(t)
    expect(response.status).to eq(422)
  end

  it "atomically adds historical participation and fish, validates both confirmations, and retries safely" do
    t = settle(create_running)
    attrs = { quick_supplement: "true", quick_participation_confirm: "true", quick_reserved: "false", quick_name: "Anh Tú" }
    report(t, **attrs.merge(late_confirm: "false"))
    expect(response.status).to eq(422)
    report(t, **attrs.merge(quick_participation_confirm: "false"))
    expect(response.status).to eq(422)
    report(t, **attrs.merge(weight_kg: "6.9"))
    expect(response.status).to eq(422) # cannot assign a single weight to two fish
    expect(t.seat_events.where(action: "supplement").count).to eq(0)
    expect(t.weighings.count).to eq(0)
    key = SecureRandom.uuid
    report(t, **attrs.merge(request_key: key, weighed_at: local(1.hour.ago)))
    expect(response.status).to eq(200)
    expect(t.weighings.count).to eq(2)
    expect(t.weighings.pluck(:caught_at)).to eq([nil, nil])
    expect(t.weighings.all?(&:confirmed_window?)).to eq(true)
    expect(t.seat_events.where(action: "supplement").count).to eq(1)
    expect(t.seat_assignments.occupied.count).to eq(0)
    report(t, **attrs.merge(request_key: key, weighed_at: local(1.hour.ago)))
    expect(response.status).to eq(200)
    expect(t.weighings.count).to eq(2)
    expect(t.reload.manual_count).to eq(1)
  end

  it "filters the supplementary flag and name using the existing public privacy switches" do
    t = settle(create_running)
    supplement(t, angler_label: "Tên riêng")
    expect(response.status).to eq(200)
    t.update!(visibility_mode: "public", visibility_fields: t.visibility_fields.merge("booked" => false, "names" => false, "seats" => true))
    sign_in(viewer)
    get "/giai-dau/#{t.id}.json"
    expect(response.status).to eq(200)
    row = response.parsed_body["seats"].find { |item| item["number"] == 5 }
    expect(row).not_to have_key("supplemented")
    expect(row).not_to have_key("angler_label")
    expect(response.parsed_body).not_to have_key("seat_events")
  end
end
