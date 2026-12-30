const assert=require("node:assert/strict"),fs=require("node:fs");
const source=fs.readFileSync(__dirname+"/../assets/javascripts/discourse/components/sorae-gifts.gjs","utf8");
const code=source.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
const calls=[];
const Gifts=new Function("Component","ajax","clearDraft","FormData","window",code+";return Gifts;")(
class {constructor(owner,args){this.args=args;}},async(url,opts)=>calls.push(opts.data),()=>{},class{constructor(form){this.form=form;}get(k){return this.form[k];}},{confirm:()=>true});
const row=(id,visit,reward="Gà",approved=false)=>({id,seat:1,visit_id:visit,session_key:"visit:"+visit,fish_ids:[id],reward,program_title:"Quà",approved,delivered:false});
const data={id:55,gifts:[{id:9,title:"Quà",grants:[row(1,100),row(2,100),row(3,101),row(4,100,"Cám"),{...row(5,100),revoked:true}]}]};
const g=new Gifts(null,{data,manage:true,onRefresh:async()=>{}});
(async()=>{
 let a=g.gifts[0];assert.equal(a.groups.length,3);
 let group=a.groups.find(x=>x.visitId===100&&x.reward==="Gà");
 assert.equal(group.total,2);g.toggleGroup(9,group,{target:{checked:true}});
 data.gifts[0].grants.push(row(6,100));
 a=g.gifts[0];assert.equal(a.selectedApproval,2);
 await g.batchSelected(a,"approve_batch");assert.equal(calls[0].grant_ids,"1,2");
 assert.equal(calls[0].operation,"approve_batch");
 for(const x of data.gifts[0].grants)if(x.id===1||x.id===2)x.approved=true;
 group=g.gifts[0].groups.find(x=>x.visitId===100&&x.reward==="Gà");
 await g.groupDeliver(9,group,{preventDefault(){},currentTarget:{quantity:"1"}});
 assert.equal(calls[1].grant_ids,"1");
 await g.groupAdjust(9,group,{preventDefault(){},currentTarget:{delta:"2",reason:"Bổ sung"}});
 assert.equal(calls[2].delta,2);assert.equal(calls[2].grant_ids,"1,2,6");
 g.args.visitId=101;assert.equal(g.gifts[0].groups.length,1);assert.equal(g.gifts[0].pendingTotal,1);
 g.args.visitId=null;
 for(let i=7;i<15;i++)data.gifts[0].grants.push({...row(i,100,i%2?"Gà":"Cám",true),delivered:true,delivered_at:new Date(2026,11,30,10,i).toISOString()});
 assert.equal(g.journalRows.length,5);assert.equal(g.journal.length,8);g.journalReward="Gà";assert.equal(g.journal.length,4);
 console.log("PASS 040: distinct visits/reward revisions, explicit selected IDs, partial delivery, adjust payload, visit scope, revocations and journal filter/preview");
})().catch(e=>{console.error(e);process.exitCode=1;});
