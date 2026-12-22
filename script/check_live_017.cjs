// Logic tests only. Use the Ember production build for template coverage.
const fs=require('node:fs'),assert=require('node:assert/strict');
function component(file,name){
  const source=fs.readFileSync(__dirname+'/../assets/javascripts/discourse/components/sorae-'+file+'.gjs','utf8');
  const code=source.replace(/^import .*$/gm,'').replace(/<template>[\s\S]*?<\/template>/g,'').replace(/@(tracked|action)\s+/g,'').replace('export default class','class');
  return new Function("Component",code+';return '+name)(class {});
}
const Board=component('live-board','LiveBoard');
const b=Object.create(Board.prototype);
const seats=Array.from({length:500},(_,i)=>({number:i+1,count:i%3}));
const data={id:1,display:{fish_count:true,seats:true,ranking:true,awards:true},competition:true,seats,
awards:[{key:"min",kind:"smallest",title:"Cá bé",result:{seat:28,weight_grams:350}}],
standings:{min:[{seat:28,weight_grams:350},{seat:11,weight_grams:620}]},
gifts:[{id:1,title:"Rung",stock:30,remaining:1,seat_totals:{28:{approved:10,delivered:8}}}],
history:[{id:100,seat:28}],latest_id:100};
Object.assign(b,{data,args:{},seatSearch:"",seatFilter:"all",excluded:[],flash:[],seen:new Set([100]),queue:[],metricKey:"awardmin",activeSeat:28,slide:0});
assert.equal(b.gridRows.length,500);
assert.equal(b.gridRows[27].value,350);
assert.equal(b.gridRows[27].leader,true);
assert.equal(b.gridRows[0].value,"—");
b.listMode=true;
assert.deepEqual(b.gridRows.map(r=>r.number),[28,11]);
b.chooseMetric("gift1");
assert.equal(b.gridRows[27].value,8);
assert.equal(b.seatSummary.at(-1).value,10);
assert.equal(b.playlist.filter(p=>p.grid).length,13);
b.changeModule("f0");
assert.equal(b.playlist.filter(p=>p.grid).length,12);
const next=structuredClone(data);
next.latest_id=101;next.latest_seat=28;next.history.unshift({id:101,seat:28,weight_grams:300});
next.awards[0].result.weight_grams=300;next.gifts[0].seat_totals[28].delivered=9;
b.notifyChanges(data,next);b.notifyChanges(next,next);
assert.equal(b.queue.length,1);assert.match(b.queue[0],/Đã trao/);assert.match(b.queue[0],/Cá bé/);
b.data={display:{},awards:[]};assert.equal(b.playlist.length,1);
const Form=component("giai-dau-form","TournamentForm");
const f=Object.create(Form.prototype);
f.changeMarkdown({target:{value:"Nội dung"}});f.changeMarkdown({});
assert.equal(f.markdown,"Nội dung");
console.log("PASS: 500 seats, category ranking, approved/delivered, TV groups, consolidated updates, empty state, editor objects");
