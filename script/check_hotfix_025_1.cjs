// Offline checks for the shared date widget: no Discourse/Ember runtime.
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const root=path.resolve(__dirname,"..");
const component=path.join(root,"assets/javascripts/discourse/components/sorae-datetime.gjs");
const source=fs.readFileSync(component,"utf8");
const code=source.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
const DateTime=new Function("Component", code+";return SoraeDateTime;")(class {constructor(args){this.args=args;}});
const hidden={value:""};
const event=value=>({target:{value},currentTarget:{closest(){return {querySelector(){return hidden}}}}});
for(const [args,expected] of [[{},""],[{value:null},""],[{value:123},""],[{value:"2026-12-23T18:30"},"2026-12-23T18:30"]]){
 const d=new DateTime(args);
 assert.equal(d.value,expected);
 assert.deepEqual(d.hourSelected,{["v"+d.hour]:true});
 assert.deepEqual(d.minuteSelected,{["v"+d.minute]:true});
}
const d=new DateTime({name:"starts_at"});
d.change("hour",event("23"));d.change("minute",event("59"));
assert.equal(d.value,"");assert.equal(hidden.value,"");assert.equal(d.hour,"23");assert.equal(d.minute,"59");
d.change("date",event("2026-12-23"));assert.equal(d.value,"2026-12-23T23:59");assert.equal(hidden.value,d.value);
d.change("hour",event("00"));d.change("minute",event("00"));assert.equal(d.value,"2026-12-23T00:00");
d.restore(event("2026-12-24T06:15"));assert.equal(d.date,"2026-12-24");assert.equal(d.hour,"06");assert.equal(d.minute,"15");
d.change("date",event(""));assert.equal(d.value,"");assert.equal(hidden.value,"");
const controlled=new DateTime({value:"2026-12-23T18:30",onChange(e){controlled.args.value=e.target.value;}});
controlled.change("minute",event("45"));assert.equal(controlled.value,"2026-12-23T18:45");
controlled.restore(event("2026-12-24T06:00"));assert.equal(controlled.value,"2026-12-24T06:00");
const template=source.match(/<template>([\s\S]*?)<\/template>/)[1];
assert.ok(!template.includes("{{#each"));
for(const [field,max] of [["hourSelected",24],["minuteSelected",60]]){
 const options=[...template.matchAll(new RegExp('<option value="(\\d{2})" selected=\\{\\{this\\.'+field+'\\.v(\\d{2})\\}\\}>(\\d{2})</option>','g'))];
 assert.equal(options.length,max);
 options.forEach((m,i)=>assert.deepEqual(m.slice(1),Array(3).fill(String(i).padStart(2,"0"))));
}
const form=fs.readFileSync(path.join(root,"assets/javascripts/discourse/components/sorae-giai-dau-form.gjs"),"utf8");
for(const token of ["Thông tin chung","Thời gian và giá ca","Cách ghi nhận cá","Điều kiện tính giải","Quản lý ca câu","Giải thưởng","Điều lệ và nội dung hiển thị","this.submitTitle"])assert.ok(form.includes(token),token);
console.log("PASS: fixed 24-hour option sets, blank/create/edit/controlled timestamps, draft restore, form section presence.");
