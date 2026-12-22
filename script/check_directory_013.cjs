// Framework-independent source and view-model smoke checks; not Ember integration.
const fs=require("node:fs"), path=require("node:path"), assert=require("node:assert/strict");
const root=path.resolve(__dirname,".."), components=path.join(root,"assets/javascripts/discourse/components");
const source=fs.readFileSync(path.join(components,"sorae-giai-dau-board.gjs"),"utf8");
const body=source.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
const Board=new Function("Component",body+"; return TournamentBoard;")(class {constructor(model){this.args={model};}});
const items=[
{id:1,title:"A",status:"running",list_bucket:"running",display:{schedule:true,location:true},ends_at_iso:"2026-12-22T12:00:00Z",preview_awards:[{kind:"biggest",seat:2,weight_grams:7090}]},
{id:2,title:"B",status:"running",list_bucket:"settling",display:{schedule:true},ends_at_iso:"2025-01-01T00:00:00Z"},
{id:3,title:"C",status:"open",list_bucket:"upcoming",display:{schedule:false}},
{id:4,title:"D",status:"finished",list_bucket:"finished",display:{schedule:true}},
{id:5,title:"E",status:"cancelled",list_bucket:"cancelled"}];
const board=new Board({items,server_now:"2026-12-22T10:00:00Z",owner:"a&b",q:"hồ câu",kind:"event",day:"2026-12-22",status:"running",page:2,has_more:true,totals:{running:2,settling:1,finished:3}});
assert.deepEqual(board.sections.map(x=>x.key),["running","settling","upcoming","finished","cancelled"]);
assert.equal(board.items[0].previewAwards[0].value,"7,09 kg");
assert.equal(board.items[0].remainingLabel,"Còn 2h 0p");
assert.equal(board.items[2].remainingLabel,"");
assert.equal(board.totals[0].count,6);
for(const [link,page] of [[board.previousPage,1],[board.nextPage,3]]){
 const u=new URL(link,"https://sorae.vn");
 assert.equal(u.searchParams.get("owner"),"a&b");
 assert.equal(u.searchParams.get("q"),"hồ câu");
 assert.equal(u.searchParams.get("kind"),"event");
 assert.equal(u.searchParams.get("status"),"running");
 assert.equal(u.searchParams.get("day"),"2026-12-22");
 assert.equal(u.searchParams.get("page"),String(page));
}
assert.equal(new URL(board.mineLink,"https://sorae.vn").searchParams.get("owner"),null);
const live=fs.readFileSync(path.join(components,"sorae-live-board.gjs"),"utf8");
const tv=live.slice(live.indexOf('<div class="sl-tv-stage">'),live.indexOf('<div class="sl-scoreboard-hero">'));
assert.ok(!/sl-tv-map|sl-tv-seat-grid|Sơ đồ ô câu/.test(tv));
assert.ok(tv.includes("sl-tv-ranking")&&tv.includes("sl-tv-recent")&&tv.includes("sl-tv-gifts"));
assert.ok(live.slice(live.indexOf('<div class="sl-scoreboard-hero">')).includes("sorae-seat-section"));
const controller=fs.readFileSync(path.join(root,"app/controllers/sorae_tournaments/tournaments_controller.rb"),"utf8");
assert.ok(controller.indexOf('scope.where(identity).where(owner_id: owner_user.id)')<controller.indexOf('totals = scope.except'));
const visibility=fs.readFileSync(path.join(root,"app/models/sorae_tournaments/visibility.rb"),"utf8");
assert.ok(visibility.includes('data.except!(:owner, :owner_info) unless f["identity"]'));
console.log("PASS: grouping, totals, snapshot remaining, award units, filter pagination, owner URL, no TV map, normal seats retained, privacy source guards.");
