// View-model and source regression checks, not a browser or Ember integration test.
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const root=path.resolve(__dirname,"..");
const file=path.join(root,"assets/javascripts/discourse/components/sorae-giai-dau-board.gjs");
const source=fs.readFileSync(file,"utf8");
const code=source.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
const Board=new Function("Component",code+";return TournamentBoard;")(class {constructor(model){this.args={model};}});
const model={server_now:"2026-12-22T10:00:00Z",items:[
 {id:1,status:"finished",title:"Giải cũ",list_bucket:"finished",display:{schedule:true},starts_label:"21/12/2026 · 06:00",ends_label:"21/12/2026 · 18:00",can_delete:false},
 {id:2,status:"running",title:"Săn chép",pond_name:"Hồ câu Chí Kiên",list_bucket:"running",display:{schedule:true},ends_at_iso:"2026-12-22T12:00:00Z",share_path:"/giai-dau/test",pond_logo:{url:"/pond.png"},event_logo:{url:"/event.png"}},
 {id:3,status:"running",title:"Chờ tổng kết",list_bucket:"settling",display:{schedule:false},can_delete:true},
 {id:4,status:"open",title:"Giải sắp tới",list_bucket:"upcoming",display:{schedule:true},starts_label:"25/12/2026 · 06:00",ends_label:"26/12/2026 · 18:00"},
 {id:5,status:"cancelled",title:"Hủy",list_bucket:"cancelled",display:{schedule:false}}
]};
const board=new Board(model);
const rows=board.directoryItems;
assert.deepEqual(rows.map(r=>r.id),[2,3,4,1,5]);
assert.equal(rows[0].initials,"CK");assert.equal(rows[0].logo,"/pond.png");
assert.equal(rows[0].compactTime,"Còn 2h 0p");assert.equal(rows[1].compactTime,"");
assert.equal(rows[1].statusBucket,"settling");
assert.equal(rows[2].compactTime,"25/12/2026 · 06:00 – 26/12/2026 · 18:00");
assert.equal(rows[3].compactTime,"21/12/2026 · 06:00 – 18:00");
assert.equal(rows[0].hasActions,true);assert.equal(rows[1].hasActions,true);assert.equal(rows[3].hasActions,false);
let closed=false;board.closeDirectoryMenu({target:{closest:()=>true},currentTarget:{closest:()=>({removeAttribute:(a)=>{assert.equal(a,"open");closed=true;}})}});assert.ok(closed);
const grid=source.slice(source.indexOf('<div class="sorae-list sorae-directory-grid"'),source.indexOf('<nav class="sorae-pagination"'));
assert.ok(grid.includes('this.directoryItems key="id"')&&!grid.includes("group.items"));
assert.ok(grid.includes("t.owner_info.path")&&grid.includes("t.owner_info.avatar_url")&&grid.includes("@{{t.owner_info.username}}"));
assert.ok(grid.includes("t.pond_path")&&grid.includes("t.display.booked")&&grid.includes("t.display.capacity")&&grid.includes("t.display.fish_count"));
assert.ok(grid.includes("t.share_path")&&grid.includes("{{#if t.can_delete}}")&&grid.includes("this.deleteTournament"));
assert.ok(!/previewAwards|preview_gift|fee_label|<progress/.test(grid));
const css=fs.readFileSync(path.join(root,"assets/stylesheets/sorae-giai-dau.scss"),"utf8").split("/* 0.1.17")[1];
assert.ok(css.includes("grid-template-columns: repeat(2, minmax(0, 1fr))")&&css.includes("@media (max-width: 650px)")&&css.includes("grid-template-columns: minmax(0, 1fr)")&&css.includes("grid-column: auto"));
assert.ok(css.includes(".sorae-directory-main-link::after")&&css.includes(".sorae-directory-secondary-link { position: relative; z-index: 2;"));
console.log("PASS: single ordered directory, 2/1 column rules, odd card width, compact time, logo fallback, owner links, menu permissions, privacy guards.");
