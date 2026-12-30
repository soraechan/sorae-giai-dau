const fs=require("node:fs"),assert=require("node:assert/strict");
const s=fs.readFileSync(__dirname+"/../assets/javascripts/discourse/components/sorae-gifts.gjs","utf8");
const code=s.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
const calls=[];
const Gifts=new Function("Component","ajax","clearDraft","FormData","window",code+";return Gifts;")(
class{constructor(owner,args){this.args=args;}},async(url,opts)=>calls.push(opts.data),()=>{},class{constructor(form){this.form=form;}get(k){return this.form[k];}},{confirm:()=>true});
const row=(id,visit,opts={})=>({id,seat:1,visit_id:visit,session_key:"visit:"+visit,session_ca:"Ca "+visit,session_label:"Ca "+visit+" · Vào 08:00",fish_ids:[id],reward:"1 con gà",program_title:"Lên cá tặng gà",registered_at:"2026-12-30T04:00:00Z",...opts});
const data={id:55,gifts:[{id:9,title:"Lên cá tặng gà",grants:[row(1,1,{approved:true}),row(2,1,{approved:true}),row(3,2),...Array.from({length:20},(_,i)=>row(i+10,i+3,{approved:true,delivered:true,delivered_at:"2026-12-30T05:00:00Z"}))]}]};
(async()=>{
  const g=new Gifts(null,{data,manage:true,onRefresh:async()=>{}});
  assert.equal(g.gifts[0].modeApprove,true);
  assert.equal(g.gifts[0].groups.length,1);
  assert.equal(g.gifts[0].groups[0].sessionCa,"Ca 2");
  g.setGroupMode(9,"deliver");
  assert.equal(g.gifts[0].groups[0].sessionCa,"Ca 1");
  await g.groupDeliverAll(9,g.gifts[0].groups[0]);assert.equal(calls[0].grant_ids,"1,2");
  assert.equal(g.journalRows.length,3);assert.equal(g.journalMore,true);
  const key=g.journalRows[0].key;g.toggleJournal(key);assert.equal(g.journalRows[0].expanded,true);g.toggleJournal(key);assert.equal(g.journalRows[0].expanded,false);
  assert.equal(g.rewardTotals[0].count,20);
  g.moreJournal();assert.equal(g.journalRows.length,13);g.lessJournal();assert.equal(g.journalRows.length,3);
  const scoped=new Gifts(null,{data,manage:true,visitId:2});
  assert.equal(scoped.gifts[0].groups[0].sessionCa,"Ca 2");
  g.setGroupMode(9,"all");assert.equal(g.gifts[0].groups.length,22);
  g.setGroupMode(9,"approve");data.gifts[0].grants[2].approved=true;assert.equal(g.gifts[0].groups.length,0);
  assert.match(s,/\{\{#if gift\.groups\.length\}\}\{\{#unless gift\.modeAll\}\}/);
  assert.match(s,/class="sl-gift-journal-entry"/);
  console.log("PASS 042: scoped visits, quick delivery, empty actions guard, all filter and journal paging");
})().catch(e=>{console.error(e);process.exitCode=1;});
