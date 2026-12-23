// Offline view-model tests. The corresponding Rails request specs require Discourse.
const fs = require("node:fs"), path = require("node:path"), assert = require("node:assert/strict");
const root = path.resolve(__dirname, ".."), read = p => fs.readFileSync(path.join(root, p), "utf8");
const source = file => read("assets/javascripts/discourse/components/" + file);
let requests = [], reports = [];
class FakeFormData {
  constructor(form) { this.fields = new Map(Object.entries(form.fields)); }
  delete(k) { this.fields.delete(k); }
  [Symbol.iterator]() { return this.fields[Symbol.iterator](); }
}
function model(file, klass) {
  const code = source(file).replace(/^import .*$/gm, "").replace(/<template>[\s\S]*?<\/template>/g, "").replace(/@(tracked|action)\s+/g, "").replace("export default class", "class");
  return new Function("Component", "ajax", "clearDraft", "FormData", "uploadWeighing", "requestAnimationFrame", code + ";return " + klass + ";")(
    class { constructor(args) { this.args = args; } },
    async (url, req) => { requests.push({url,req}); return {success:true}; },
    form => { form.cleared = true; }, FakeFormData,
    async (url,payload) => { reports.push({url,payload}); }, () => {}
  );
}
const Form = model("sorae-giai-dau-form.gjs", "TournamentForm");
const create = new Form({});
assert.equal(create.recordingMode, "flexible");
assert.equal(create.noStartDate, true);
create.setSchedulePreset("scheduleStart", "06:00"); assert.equal(create.scheduleStart, "");
create.setSchedule("scheduleStart", {target:{value:"2026-12-23T08:21"}});
create.setSchedulePreset("scheduleStart","06:00");
create.setSchedule("scheduleEnd",{target:{value:"2026-12-24T06:30"}});
assert.equal(create.scheduleDuration, "Thời lượng: 24 giờ 30 phút");
create.setSchedule("scheduleEnd",{target:{value:"2026-12-23T05:59"}});
assert.equal(create.scheduleDuration,"Giờ kết thúc phải sau giờ bắt đầu.");
const edit = new Form({item:{mode:"live",program_kind:"tournament", starts_at:"2026-12-23T06:00",ends_at:"2026-12-23T21:00",can_edit_schedule:true,can_edit_scoring:true,can_edit_full:false}});
assert.equal(edit.scheduleDuration,"Thời lượng: 15 giờ");
assert.equal(edit.submitTitle,"Lưu & cập nhật"); assert.equal(edit.canEditScoring,true);
edit.restoreDraft({detail:{starts_at:"2026-12-23T07:00",ends_at:"2026-12-23T17:00"}});
assert.equal(edit.scheduleDuration,"Thời lượng: 10 giờ");
assert.equal(edit.mode,"live");assert.equal(edit.showPrivacyNote,false);
const formTemplate = source("sorae-giai-dau-form.gjs");
const names = [...new Set([...formTemplate.matchAll(/\b(?:name|@name)="([^"]+)"/g)].map(m=>m[1]))].sort();
assert.deepEqual(names, ["address","capacity","ends_at","fee_text","fishing_type","min_weight_kg","mode","one_award_per_seat","photo_required","pond_name","prizes","prizes_markdown","program_kind","qualifying_species","recording_mode","rules","rules_markdown","seat_warning_minutes","starts_at","title"]);
for (const token of ["<AwardEditor", "<NativeEditor", "rulesMarkdownFlag", "prizesMarkdownFlag", "this.canEditScoring", "this.canEditSchedule"]) assert.ok(formTemplate.includes(token),token);

const Live = model("sorae-live-board.gjs", "LiveBoard");
function board(status) {
  const b = Object.create(Live.prototype);
  Object.assign(b, { args:{}, now:Date.parse("2026-12-23T12:00Z"), offset:0, data:{id:1,can_manage:true,status,
    ends_at_iso:"2026-12-23T13:00Z",recording_mode:"flexible",display:{booked:true,fish_count:true},
    seats:[{number:1,count:0,occupied:false},{number:2,count:3,occupied:false,supplemented:true},{number:3,count:1,occupied:true}]},
    activeSeat:1, seatDraft:{}, seatFilter:"all", seatSearch:"", weighKey:"test-request-key-0001", weighUnit:"kg", busy:false, lateConfirmed:false });
  b.perform=async task=>task();
  b.clearPhoto=()=>{};
  return b;
}
const ev=form=>({currentTarget:form,preventDefault(){},submitter:{value:"report"}});
(async()=>{
  const b=board("settling");
  b.toggleReceive();assert.equal(b.receiveSupplement,true);assert.equal(b.sessionStart,"");assert.equal(b.sessionEnd,"");
  assert.equal(b.receiveKey,"supplement-1");
  const form={fields:{angler_label:"",session_starts_at:""}};
  await b.saveSupplement(ev(form));assert.equal(requests.length,0);assert.match(b.error,/xác nhận/);
  b.confirmParticipation({target:{checked:true}});
  let opened; b.openWeigh=seat=>opened=seat;
  await b.saveSupplement(ev(form));
  assert.equal(requests[0].req.data.seat_action,"supplement");
  assert.equal(requests[0].req.data.participation_confirm,"true");
  assert.equal(requests[0].req.data.session_starts_at,"");
  assert.equal(opened,1);assert.equal(form.cleared,true);assert.equal(b.activeSeat,null);
  b.activeSeat=2;assert.equal(b.canSupplementCurrentSeat,false);
  assert.equal(b.seatStatus,"Đã bổ sung");assert.equal(b.visibleSeats[1].tileState,"supplemented");
  b.seatFilter="empty";assert.equal(b.visibleSeats[1].muted,true);
  b.args.preview=true; assert.equal(b.canSupplementCurrentSeat,false);
  const r=board("settling");r.openWeigh(1);assert.equal(r.draftSeat,1);assert.equal(r.weighDraftKey,"weigh-late-1");
  r.toggleQuickReceive();assert.equal(r.quickStart,"");assert.equal(r.quickEnd,"");
  const fishForm={fields:{fish_quantity:"2",seat:"1",quick_receive:"true",quick_name:"Anh Nam",quick_start:""}};
  r.saveWeighing(ev(fishForm));assert.match(r.error,/xác nhận/);assert.equal(reports.length,0);
  r.lateConfirmed=true;r.saveWeighing(ev(fishForm));assert.match(r.error,/cần thủ/);assert.equal(reports.length,0);
  r.quickSupplementConfirmed=true;r.saveWeighing(ev(fishForm));await Promise.resolve();
  assert.equal(reports.length,1);assert.equal(reports[0].payload.quick_supplement,"true");
  assert.equal(reports[0].payload.quick_participation_confirm,"true");
  assert.equal(reports[0].payload.late_report,"true");assert.equal(reports[0].payload.quick_start,"");
  assert.ok(!Object.hasOwn(reports[0].payload,"quick_receive"));assert.ok(!Object.hasOwn(reports[0].payload,"quick_end"));
  const n=board("running");n.openWeigh(1);assert.equal(n.lateReport,false);assert.equal(n.weighDraftKey,"weigh");n.toggleQuickReceive();assert.ok(n.quickStart);n.quickReceiveHours(5);assert.ok(n.quickEnd);
  const ctrl=read("app/controllers/sorae_tournaments/tournaments_controller.rb");
  assert.ok(ctrl.includes('require_owner if %w[destroy privacy copy recurrence grant_operator revoke_operator]'));
  assert.ok(ctrl.includes('check!(late_supplement_allowed?(t)'));
  assert.ok(ctrl.includes('check!(confirmed == "true"'));
  assert.ok(ctrl.includes('elsif late_report || weighed_at > cutoff'));
  assert.ok(read("app/models/sorae_tournaments/visibility.rb").includes("s.except!(:occupied, :reserved, :supplemented)"));
  console.log("PASS 026: unified editor fields and schedule, late seat confirmation + redirect, no fake times/duplicate UI, late fish payload, normal receive unchanged, permission/privacy source contracts.");
})().catch(e=>{console.error(e);process.exitCode=1;});
