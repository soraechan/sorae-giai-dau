const assert = require("node:assert/strict");
const fs = require("node:fs");
const root = __dirname + "/../";
const component = file => fs.readFileSync(root+"assets/javascripts/discourse/components/"+file+".gjs","utf8");
const board=component("sorae-live-board"),gift=component("sorae-gifts"),rank=component("sorae-rank-table");
function extract(source,name,bindings={}){
  const code=source.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
  return new Function("Component",...Object.keys(bindings),code+";return "+name+";")(class{constructor(_owner,args){this.args=args;}},...Object.values(bindings));
}
const Live=extract(board,"LiveBoard");
const b=Object.create(Live.prototype);
const time="2026-12-30T04:45:00Z";
const seats=Array.from({length:45},(_,i)=>({number:i+1,count: i<12?13-i:0,eligible_fish_count:i<10?10-i:0,count_rank:i<10?i+1:null,biggest_rank:i<7?i+1:null,biggest_rank_grams:i<7?12000-i*1000:null,smallest_rank:i<7?7-i:null,smallest_rank_grams:i<7?900+i*100:null,occupied:i<12,session_ends_iso:new Date(Date.parse(time)+i*60000).toISOString(),delivered_gifts:i<4?4-i:0}));
const big=Array.from({length:7},(_,i)=>({seat:i+1,rank:i+1,weight_grams:12000-i*1000,weighed_at:time}));
const small=Array.from({length:7},(_,i)=>({seat:7-i,rank:i+1,weight_grams:1000+i*100,weighed_at:time}));
const counts=Array.from({length:10},(_,i)=>({seat:i+1,rank:i+1,fish_count:10-i}));
const history=Array.from({length:50},(_,i)=>({id:50-i,seat:i%5+1,weight_grams:i%2===0?1000:null,voided:i%13===0,weighed_at:time,qualified:true}));
Object.assign(b,{args:{},data:{id:5,competition:true,status:"running",can_manage:true,show_biggest:true,show_smallest:true,show_most:true,capacity:45,display:{booked:true,fish_count:true,ranking:true,history:true,awards:true,gifts:true,gift_stock:true,gift_history:true,sessions:true},category_rankings:[{kind:"biggest",rows:big},{kind:"smallest",rows:small}],count_ranking:counts,ranking:big,history,awards:[{key:"biggest",title:"Cá lớn nhất",result:{seat:1}},{key:"smallest",title:"Cá nhỏ nhất",result:{seat:7}}],bulk_weights:[{id:1,weight_grams:3000},{id:2},{id:3},{id:4}]},now:Date.parse(time),offset:0,awardDraft:{seat:""},seatDisplay:"",seatResultLimit:3,seatPageLimit:5,fullSeatResults:false,rankViews:{},historyLimit:5,historyPage:1,historySeat:"",historyStatus:"",historyCollapsed:false,bulkExpanded:false});
Object.defineProperty(b,"seats",{value:seats,writable:true});
for(const [key,first,len] of [["seat",1,12],["fish",1,12],["most",1,10],["max",1,7],["min",7,7],["gift",1,4],["time",1,12],["award",1,2]]){
  b.setSeatMode(key);
  assert.equal(b.visibleSeats.length,45,key+" seat map");
  assert.equal(b.seatResults.length,len,key+" result count");
  assert.equal(b.seatResults[0].number,first,key+" first row");
  const limit=["max","min","most"].includes(key)?3:key==="seat"?5:8;
  assert.equal(b.shownSeatResults.length,Math.min(len,limit),key+" preview");
  if(key==="seat"){b.moreSeatPage();assert.equal(b.shownSeatResults.length,len);b.resetSeatPage();assert.equal(b.shownSeatResults.length,5);}else{b.toggleSeatResults();assert.equal(b.shownSeatResults.length,len);}
}
b.setSeatMode("max");assert.equal(b.seatResults[0].rankBadge,"🥇 1");assert.equal(b.seatResults[1].rankBadge,"🥈 2");assert.equal(b.seatResults[2].rankBadge,"🥉 3");
b.changeSeatLimit({target:{value:"3"}});assert.equal(b.shownSeatResults.length,3);b.changeSeatLimit({target:{value:"10"}});assert.equal(b.shownSeatResults.length,7);
b.changeSeatLimit({target:{value:"0"}});assert.equal(b.seatLimit,10);
b.setSeatMode("min");assert.equal(b.seatResults[0].number,7);
assert.deepEqual(b.categoryRankViews.map(g=>g.rows.length),[3,3]);
assert.equal(b.countRankView.rows.length,3);
const sample=b.rankView("test",[{seat:1,session_label:"Ca 3 · Vào 30/12 14:38 · Ra 30/12 19:43"},{seat:1,session_label:"Ca 4 · Vào 30/12 23:30 · Ra 31/12 01:00"},{seat:3}]);
assert.equal(sample.rows[0].rankCa,"Ca 3");
assert.equal(sample.rows[0].rankSessionTime,"30/12 · 14:38 – 19:43");
assert.equal(sample.rows[1].rankSessionTime,"30/12 23:30 → 31/12 01:00");
assert.equal(sample.rows[2].rankCa,"");
b.changeRankLimit("category-biggest",{target:{value:"5"}});assert.deepEqual(b.categoryRankViews.map(g=>g.rows.length),[5,3]);
b.toggleRankAll("category-biggest");assert.deepEqual(b.categoryRankViews.map(g=>g.rows.length),[7,3]);
b.toggleRank("category-smallest");assert.equal(b.categoryRankViews[1].collapsed,true);assert.equal(b.categoryRankViews[0].collapsed,false);
b.changeRankLimit("count",{target:{value:"10"}});assert.equal(b.countRankView.rows.length,10);
b.data.category_rankings=[{kind:"biggest",rows:big}];assert.equal(b.weightRankView.rows.length,3);
b.data.category_rankings=[];b.data.ranking=[];assert.equal(b.weightRankView.rows.length,0);
assert.equal(b.displayHistory.length,5);
assert.equal(b.historyPages,10);b.pageJournal(1);assert.equal(b.currentHistoryPage,2);
b.changeJournal("historySeat",{target:{value:"3"}});assert.equal(b.currentHistoryPage,1);assert.equal(b.filteredHistory.length,10);
b.changeJournal("historyLimit",{target:{value:"20"}});assert.equal(b.displayHistory.length,10);
b.changeJournal("historyStatus",{target:{value:"weighed"}});assert.ok(b.filteredHistory.every(r=>r.has_weight&&!r.voided));
b.changeJournal("historyStatus",{target:{value:"voided"}});assert.ok(b.filteredHistory.every(r=>r.voided));
b.historyPage=99;assert.equal(b.currentHistoryPage,b.historyPages);
b.changeJournal("historySeat",{target:{value:"45"}});assert.equal(b.displayHistory.length,0);assert.equal(b.historyPages,1);
assert.equal(b.bulkPreview.length,3);b.toggleBulk();assert.equal(b.bulkPreview.length,4);
b.data.display.ranking=false;assert.ok(b.visibleSeats.every(s=>!s.rankBadge));
b.args.preview=true;assert.equal(b.showManage,false);assert.ok(b.history.every(r=>!r.can_correct&&!r.can_void));
b.args.preview=false;
assert.equal(b.awardSeatChoices.length,45);
b.selectAwardSeat(11);assert.equal(b.awardDraft.seat,"11");
assert.equal(b.awardSeatChoices.find(r=>r.selected).n,11);
assert.match(board,/fn this\.openCorrection r/);assert.match(board,/fn this\.voidWeighing r.id/);
assert.doesNotMatch(board,/<RankTable\b/);
assert.match(board,/this\.countRankView\.rows as \|r\|/);
assert.match(board,/this\.weightRankView\.rows as \|r\|/);
assert.match(board,/this\.categoryRankViews key="key"/);
assert.match(board,/this\.shownSeatResults key="resultKey"/);
assert.match(board,/sl-award-seat-picker/);
assert.match(board,/sl-section-nav" {{sectionNav}}/);
for(const s of [board,gift,rank])assert.doesNotMatch(s,/as \|option\|/);
// Restore v35 gift API semantics with a mock browser form and AJAX.
const sent=[];
const Gifts=extract(gift,"Gifts",{ajax:async(url,options)=>{sent.push({url,...options});},clearDraft(){},FormData:class{constructor(form){this.form=form;}*[Symbol.iterator](){yield* Object.entries(this.form.fields);}},requestAnimationFrame:fn=>fn(),document:{getElementById:()=>null}});
const g=new Gifts(null,{data:{id:5,starts_at:"2026-12-30T06:00",ends_at:"2026-12-30T18:00"},onRefresh:async()=>{}});
const fields={title:"Quà sáng",reward:"1 phần quà",stock:"",starts_at:"2026-12-30T06:00",ends_at:"2026-12-30T18:00",fish_per_gift:"1",min_weight_kg:"0",species:"",seat_limit:"",stackable:"true"};
async function run(){
  g.toggle();assert.equal(g.editing,true);assert.equal(g.dates.start,fields.starts_at);
  await g.save({preventDefault(){},currentTarget:{fields}});
  assert.equal(sent[0].url,"/giai-dau/5/gift-program.json");
  assert.deepEqual(sent[0].data,fields);assert.equal(g.editing,false);
  g.edit({id:9,can_edit:true,title:"Quà sáng",stock:10,manual:true,stackable:false,starts_at:fields.starts_at,ends_at:fields.ends_at});
  assert.equal(g.editing,true);assert.equal(g.createManual,true);assert.equal(g.createStackable,false);
  const edit={...fields,stock:"10",manual:"true"};delete edit.stackable;
  await g.save({preventDefault(){},currentTarget:{fields:edit}});
  assert.deepEqual(sent[1].data,{...edit,stackable:"false",operation:"edit",gift_id:9});assert.equal(g.editing,false);
  // Check the payload is still sent once and closes correctly on a repeated create.
  g.toggle();await g.save({preventDefault(){},currentTarget:{fields}});assert.equal(sent.length,3);assert.equal(g.editing,false);
  console.log("PASS 038: 45-seat map, all 8 modes, actual rank getters, independent top limits, journal paging/filters, privacy, award selector and create/edit gift payloads.");
}
run().catch(error=>{console.error(error);process.exitCode=1;});
