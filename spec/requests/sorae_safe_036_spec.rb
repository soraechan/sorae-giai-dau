# frozen_string_literal: true
RSpec.describe SoraeTournaments::TournamentsController, type: :request do
  fab!(:admin)
  fab!(:reviewer) { Fabricate(:admin) }
  before do
    SiteSetting.sorae_giai_dau_bat = true
    SiteSetting.sorae_giai_dau_manager_only = false
    SiteSetting.sorae_safe_paused = false
  end
  def local(time)
    time.in_time_zone("Asia/Ho_Chi_Minh").strftime("%Y-%m-%dT%H:%M")
  end
  it "requires independent approval, blocks operations before approval and invalidates material changes" do
    sign_in(admin)
    post "/giai-dau/create.json", params: { tournament: {
      mode: "live", program_kind: "tournament", title: "Kiểm duyệt", pond_name: "Hồ thử",
      address: "Hà Nội", fishing_type: "Câu đài", capacity: "45", rules: "Thi đấu thể thao",
      starts_at: local(2.hours.ago), ends_at: local(2.hours.from_now) } }
    expect(response.status).to eq(201)
    t = SoraeTournaments::Tournament.find(response.parsed_body["id"])
    expect(t.safe_state).to eq("draft")
    expect(SoraeTournaments::Safe.allowed?(t)).to eq(false)
    expect { SoraeTournaments::Safe.guard!(t) }.to raise_error(SoraeTournaments::Safe::Error)
    post "/giai-dau/#{t.id}/safe-submit.json", params: {
      source: "owner", reward_type: "goods", fees: "Không", explanation: "Chủ hồ tài trợ hiện vật",
      consent: "true", terms_version: SoraeTournaments::Safe::VERSION }
    expect(response.status).to eq(200)
    expect(t.reload.safe_state).to eq("pending")
    review = { decision: "approved", reason: "Đã kiểm tra hồ sơ", verified: "true", revision: t.safe_revision }
    expect { t.with_lock { SoraeTournaments::Safe.review!(t, admin, review) } }.to raise_error(SoraeTournaments::Safe::Error)
    sign_in(reviewer)
    post "/giai-dau/#{t.id}/safe-review.json", params: review
    expect(response.status).to eq(200)
    expect(t.reload.safe_state).to eq("approved")
    expect { SoraeTournaments::Safe.guard!(t) }.not_to raise_error
    SiteSetting.sorae_safe_paused = true
    expect { SoraeTournaments::Safe.guard!(t) }.to raise_error(SoraeTournaments::Safe::Error)
    SiteSetting.sorae_safe_paused = false
    t.with_lock do
      snapshot = SoraeTournaments::Safe.snapshot(t)
      t.update!(fee_vnd: t.fee_vnd + 1000)
      SoraeTournaments::Safe.invalidate!(t, admin.id, snapshot)
    end
    expect(t.reload.safe_state).to eq("changes")
    expect { SoraeTournaments::Safe.guard!(t) }.to raise_error(SoraeTournaments::Safe::Error)
    expect(SoraeTournaments::SafeAudit.where(tournament_id: t.id).pluck(:operation)).to include("submit", "review", "material_change")
  end
end
