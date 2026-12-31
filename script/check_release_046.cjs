const assert=require("node:assert/strict"), fs=require("node:fs");
const code=fs.readFileSync(__dirname+"/../assets/javascripts/discourse/components/sorae-competition-entries.gjs","utf8").replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
const calls=[];
const {CompetitionEntries,parseLockText}=new Function("Component","ajax","window",code+";return {CompetitionEntries,parseLockText};")(class{constructor(_,args){this.args=args;}},async(url,opts)=>calls.push({url,data:opts.data}),{confirm:()=>true});
(async()=>{
  assert.deepEqual(parseLockText("1, 5-10; 125",125),[1,5,6,7,8,9,10,125]);
  assert.equal(parseLockText("10-5",125),null);assert.equal(parseLockText("126",125),null);
  const rows=Array.from({length:125},(_,i)=>({id:1000+i,entry_number:i+1,name:"Khách "+(i+1),group_key:i<3?"A":i<8?"B":null,group_name:i<3?"Anh A":i<8?"Anh B":null,attendance:"arrived",seat:i<30?i+1:null,received_at:null,deposit:0,sessions:1}));
  const data={id:7,status:"open",capacity:125,competition_capacity:125,excluded_seats:[],protected_seats:[1],competition_entries:rows};
  const c=new CompetitionEntries(null,{data,onRefresh:async()=>{}});
  assert.equal(c.groups[0].count,3);assert.equal(c.groups[1].count,5);assert.equal(c.groups[1].range,"4, 5, 6, 7, 8");
  assert.equal(c.batch.length,25);assert.equal(c.ready.length,30);assert.equal(c.nextDraw,31);assert.equal(c.remainingSlots,0);
  assert.equal(c.lockMap[0].disabled,true);c.toggleLock(125);assert.equal(c.lockMap[124].locked,true);
  await c.groupArrival("A");assert.equal(calls.at(-1).data.operation,"attendance_group");
  await c.closeAttendance();assert.equal(calls.at(-1).data.operation,"close_attendance");
  c.setQuery({target:{value:"Anh B"}});assert.equal(c.filtered.length,5);
  console.log("PASS 046: 125 STT, groups 3/5, lock ranges, protected seats, group attendance, readiness, 25-seat batch");
})().catch(e=>{console.error(e);process.exitCode=1});
