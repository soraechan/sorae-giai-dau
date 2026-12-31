const assert=require("node:assert/strict"),fs=require("node:fs");
const code=fs.readFileSync(__dirname+"/../assets/javascripts/discourse/components/sorae-competition-entries.gjs","utf8").replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
const calls=[];
const {CompetitionEntries,parseLockText,endOf}=new Function("Component","ajax","window","crypto",code+";return {CompetitionEntries,parseLockText,endOf};")(class{constructor(_,args){this.args=args;}},async(url,opts)=>{calls.push({url,data:opts?.data});return{profile:{revision:calls.length},plans:[{id:1,active:true,minutes:300},{id:2,active:true,minutes:600}]};},{confirm:()=>true},require("node:crypto"));
(async()=>{
assert.deepEqual(parseLockText("1, 5-10; 125",125),[1,5,6,7,8,9,10,125]);
assert.equal(endOf("2026-12-31T20:00",600),"2027-01-01T06:00");
const rows=Array.from({length:30},(_,i)=>({id:i+1,entry_number:i+1,name:"Khách "+i,seat:i+1,attendance:"waiting",received_at:null}));
const data={id:7,status:"open",capacity:45,competition_capacity:41,excluded_seats:[41,42,43,44],protected_seats:[1],competition_entries:rows,manager_managed:true,manager_batch_supported:true,manager_pond_id:9};
const c=new CompetitionEntries(null,{data,onRefresh:async()=>{}});
assert.equal(c.ready.length,30);assert.equal(c.orderEditable,false);assert.equal(c.drawMap[40].disabled,true);
c.importText="Anh Cường - 09xxxxxxxx\nAnh Cường - 09xxxxxxxx\nAnh Hiếu";assert.equal(c.importCount,3);assert.equal(c.parsed[0].phone,"09xxxxxxxx");assert.equal(c.importValid,true);
await c.loadPlans();c.start="2026-12-31T07:00";c.planId="1";c.configs={2:{planId:"2",name:"Anh B"}};assert.equal(c.receiveRows[0].end,"2026-12-31T12:00");assert.equal(c.receiveRows[1].end,"2026-12-31T17:00");
await c.receiveBatch();const batch=calls.filter(x=>x.data?.operation==="receive_competition_batch").map(x=>JSON.parse(x.data.payload));
assert.equal(batch.length,2);assert.equal(batch[0].entries.length,25);assert.equal(batch[1].entries.length,5);assert.equal(batch[0].entries[1].plan_id,2);assert.equal(batch[0].entries[1].name,"Anh B");
const d=new CompetitionEntries(null,{data:{...data,competition_entries:rows.slice(0,3).map(r=>({...r,seat:null}))},onRefresh:async()=>{}});await d.shift(1,1);assert.equal(calls.at(-1).data.entry_ids,"2,1,3");console.log("PASS 048: import, STT reorder, no attendance gate, locks, mixed ca and batching with midnight rollover");
})().catch(e=>{console.error(e);process.exitCode=1});
