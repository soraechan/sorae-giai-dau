// Offline view-model and source contracts. Request specs require a Discourse host.
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const root=path.resolve(__dirname,".."),read=p=>fs.readFileSync(path.join(root,p),"utf8");
const components="assets/javascripts/discourse/components/";
function model(file,klass){
  const code=read(components+file).replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class").replace("export function","function");
  return new Function("Component",code+";return "+klass+";")(class {constructor(args){this.args=args;}});
}

const Form=model("sorae-giai-dau-form.gjs","TournamentForm");
const co=new Form({item:{mode:"live",status:"running",can_edit_full:false,can_edit_scoring:true,can_delete:false}});
assert.equal(co.limited,true);assert.equal(co.canEditScoring,true);assert.equal(co.awardLocked,false);
const locked=new Form({item:{mode:"live",status:"finished",can_edit_full:false,can_edit_scoring:false}});
assert.equal(locked.awardLocked,true);
const Live=model("sorae-live-board.gjs","LiveBoard"), b=Object.create(Live.prototype);
Object.assign(b,{data:{can_manage:true,can_delete:false,status:"running",awards:[{key:"most",kind:"most",result:{seat:5,fish_count:4},needs_reconfirm:true,has_candidate:true},{key:"first",kind:"first",manual:true}]},args:{},busy:false,mostDraft:{},awardDraft:{},activeAwardKey:null});
assert.equal(b.canEditMost,true);
assert.equal(b.awards[0].statusLabel,"Cần xác nhận lại");assert.equal(b.awards[0].canConfirm,true);assert.equal(b.awards[1].canConfirm,true);
b.openManualAward("most");assert.equal(b.awardDraft.fish_count,"4");
assert.equal(b.canApplyRefresh(true),false);
b.setAwardField("fish_count",{target:{value:"6"}});assert.equal(b.awardDraft.fish_count,"6");
const first=b.awards[1];
assert.equal(b.manualAwardPayload(first,{seat:"5",award_time_enabled:"true",award_day:"2026-12-23",award_clock:"18:30"}).caught_at,"2026-12-23T18:30");
assert.throws(()=>b.manualAwardPayload(first,{seat:"5",award_time_enabled:"true",award_day:"2026-12-23",award_clock:"25:30"}));
b.data={...b.data,status:"settling"};assert.equal(b.confirmationRequired,true);
const ctrl=read("app/controllers/sorae_tournaments/tournaments_controller.rb"), css=read("assets/stylesheets/sorae-giai-dau.scss");
assert.ok(ctrl.includes("def finalize_auto_awards!"));assert.ok(ctrl.includes("candidate_token"));assert.ok(ctrl.includes("confirmed_auto_awards"));
assert.ok(css.includes("overflow-y: auto; overscroll-behavior: contain;"));
console.log("PASS 025: shared live scoring, confirmation labels, draft protection, optional 24h award time, late-report form contracts.");
