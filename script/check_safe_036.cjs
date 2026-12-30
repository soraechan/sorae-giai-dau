const assert = require("node:assert/strict"), fs = require("node:fs"), path = require("node:path");
const root=path.resolve(__dirname,".."), read=p=>fs.readFileSync(path.join(root,p),"utf8");
const raw=read("assets/javascripts/discourse/components/sorae-safe.gjs");
const code=raw.replace(/^import .*;\s*$/gm,"").replace(/<template>[\s\S]*<\/template>/,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
class Component { constructor(args){this.args=args;} }
const Safe=new Function("Component","ajax",code+"\nreturn SoraeSafe;")(Component,()=>{});
for(const [state,canSubmit,allowed] of [["draft",true,false],["pending",false,false],["changes",true,false],["rejected",true,false],["approved",false,true],["suspended",false,false]]) {
 const ui=new Safe({item:{safe_can_submit:true,safe:{state,allowed}}});
 assert.equal(ui.canSubmit,canSubmit); assert.ok(ui.statusLabel.length>2);
}
const paused=new Safe({item:{safe:{state:"approved",allowed:false}}});
assert.equal(paused.statusTone,"pending");assert.match(paused.statusLabel,/Tạm dừng/);
const nonOwner=new Safe({item:{safe_can_submit:false,safe:{state:"draft"}}});
assert.equal(nonOwner.canSubmit,false);
const css=read("assets/stylesheets/sorae-giai-dau.scss").split("/* SORAE SAFE:")[1];
for (const rule of ["font-size:16px","min-height:44px","overflow-wrap:anywhere","white-space:normal","@media(max-width:600px)","grid-template-columns:minmax(0,1fr)","flex:1 1 100%"]) assert.ok(css.includes(rule),rule);
for(const tone of ["approved","pending","changes","rejected","suspended"]) assert.ok(css.includes("data-state="+tone),tone);
const ctl=read("app/controllers/sorae_tournaments/tournaments_controller.rb"), safe=read("app/models/sorae_tournaments/safe.rb");
for(const token of ["Safe.submit!","Safe.review!","Safe.hold!","Safe.guard!","Safe.invalidate!","Safe.audit!","safe_resolve_report"]) assert.ok(ctl.includes(token),token);
for(const token of ["t.safe_digest == digest(t)","independent","t.safe_declaration","material_change","SiteSetting.sorae_safe_paused"]) assert.ok(safe.includes(token),token);
console.log("PASS: six moderation states, submit access, pause tone, responsive CSS rules, server guard wiring (source checks only).");
