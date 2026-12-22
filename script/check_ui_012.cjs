// Chromium fixture using actual CSS and draft modifier. No Discourse/Ember runtime.
const { chromium } = require("playwright");
const fs=require("node:fs"), assert=require("node:assert/strict"), path=require("node:path");
const root=path.resolve(__dirname,"..");
const css=fs.readFileSync(path.join(root,"assets/stylesheets/sorae-giai-dau.scss"),"utf8");
const draft=fs.readFileSync(path.join(root,"assets/javascripts/discourse/lib/sorae-drafts.js"),"utf8").replace(/^import .*$/gm,"").replace(/export /g,"");
const colors=":root{--primary:#eee;--secondary:#191919;--primary-low:#444;--primary-high:#bbb;--primary-medium:#aaa;--tertiary:#3b9add;--primary-very-low:#222;--danger:#d44;} *{box-sizing:border-box}body{margin:0;font:16px Arial;background:#191919;color:#eee} button,input,select{font:inherit}";
const stat=(label,value)=>'<div><span>'+label+'</span><strong>'+value+'</strong></div>';
const tv='<section class="sorae-giai-dau"><section class="sorae-live sorae-live-tv" data-tv-theme="dark"><div class="sl-tv-stage"><header class="sl-tv-header"><div class="sl-tv-brand"><div><div class="sl-live-status">Đang thi đấu</div><h1>Săn cá chép to nhỏ</h1><p>Hồ câu Chí Kiên · Hà Nội</p></div></div><div class="sl-tv-clock"><span>Thời gian còn lại</span><strong>04:25:11</strong><small>06:00 – 18:00</small></div><div class="sl-tv-tools"><button class="sl-btn sl-icon-btn">↩</button><button class="sl-btn sl-icon-btn">⛶</button><button class="sl-btn sl-icon-btn">🔔</button><select><option>Theo Sorae</option></select></div></header><div class="sl-tv-stats">'+stat("Đang câu","45 / 90")+stat("Lượt cân","26")+stat("Ô lên cá","20")+stat("Tổng cân","48 kg")+stat("Chưa đặt","20")+'</div><div class="sl-tv-awards">'+["Cá to nhất","Cá nhỏ nhất","Nhiều cá nhất","Khuyến khích"].map(x=>'<article><h2>'+x+'</h2><strong>Ô 34 · 7,09 kg</strong><p>Phần thưởng của nhà hồ</p></article>').join("")+'</div><div class="sl-tv-body" data-side="yes" data-seats="yes"><section class="sl-tv-map"><h2>Sơ đồ ô câu</h2><div class="sl-tv-seat-grid">'+Array.from({length:90},(_,i)=>'<div class="sl-tv-seat" data-occupied="yes"><strong>'+(i+1)+'</strong>'+(i%2===0?'<span>7,09 kg</span>':'')+'</div>').join("")+'</div><div class="sl-tv-legend">● Đang câu · Đã cân · Top cá lớn</div></section><aside class="sl-tv-side"><section class="sl-tv-ranking"><h2>Xếp hạng & số cá</h2>'+Array.from({length:6},(_,i)=>'<div><span>#'+(i+1)+' · Ô 34</span><strong>7,09 kg</strong><small>16:20</small></div>').join("")+'</section><section class="sl-tv-recent"><h2>Cá vừa lên</h2><div><span>Ô 34 · Cá chép<br><strong>7,09 kg · 16:20</strong></span></div><div><span>Ô 35 · Cá chép<br><strong>2,36 kg · 15:20</strong></span></div></section><section class="sl-tv-gifts"><h2>Rung & quà</h2><div><span>Rung sáng</span><strong>20</strong></div><div><span>Gà</span><strong>10</strong></div><div><span>Ô 9</span><strong>Quà tặng</strong></div></section></aside></div><footer class="sl-tv-footer"><span>SORAE TRỰC TIẾP</span><span>Tự đồng bộ</span></footer></div></section></section>';
const mobile='<section class="sorae-giai-dau"><section class="sorae-live"><div class="sl-scoreboard-hero"><header class="sl-header"><div class="sorae-brand-row"><div><h1>Săn cá chép to nhỏ</h1><p>Hồ câu Chí Kiên</p></div></div><div class="sl-header-actions">'+["TV","🔗","▦","🔔"].map(x=>'<button class="sl-btn sl-icon-btn">'+x+'</button>').join("")+'</div></header><div class="sl-stats sl-primary-stats">'+stat("Đang câu","45/90")+stat("Lượt cân","26")+stat("Ô lên cá","20")+stat("Tổng cân","48 kg")+'</div></div></section></section>';
(async()=>{
const b=await chromium.launch({...(process.env.CHROMIUM_PATH?{executablePath:process.env.CHROMIUM_PATH}:{}),headless:true,args:["--no-sandbox"]});
try{
const p=await b.newPage();
for(const [w,h] of [[1280,720],[1920,1080],[3840,2160]]){
await p.setViewportSize({width:w,height:h});await p.setContent('<style>'+colors+css+'</style>'+tv);
const metrics=await p.evaluate(()=>{const stage=document.querySelector(".sl-tv-stage").getBoundingClientRect();const within=e=>{const r=e.getBoundingClientRect();return r.bottom<=stage.bottom+1&&r.right<=stage.right+1&&r.top>=stage.top-1&&r.left>=stage.left-1};return {seatCount:document.querySelectorAll(".sl-tv-seat").length,within:[...document.querySelectorAll(".sl-tv-seat,.sl-tv-side section,.sl-tv-footer")].every(within),noClip:[...document.querySelectorAll(".sl-tv-side section")].every(e=>e.scrollHeight<=e.clientHeight+2),bodyWidth:document.body.scrollWidth};});
assert.equal(metrics.seatCount,90);assert.ok(metrics.within,JSON.stringify(metrics));assert.ok(metrics.noClip,JSON.stringify(metrics));assert.ok(metrics.bodyWidth<=w);
console.log("PASS TV",w,h,metrics);
}
await p.setViewportSize({width:390,height:844});await p.setContent('<style>'+colors+css+'</style>'+mobile);
assert.ok(await p.evaluate(()=>document.body.scrollWidth<=innerWidth));
assert.equal(await p.evaluate(()=>getComputedStyle(document.querySelector(".sl-primary-stats")).gridTemplateColumns.split(" ").length),2);
console.log("PASS mobile 390px: no horizontal overflow, 2 columns");
await p.route("http://sorae.test/**",r=>r.fulfill({body:'<form><input name="seat"><input name="request_key" type="hidden" value="request-key-123456"><input name="photo" type="file"><button type="submit">Save</button></form>',contentType:"text/html"}));
await p.goto("http://sorae.test/");p.on("dialog",d=>d.accept());
const mount=()=>p.evaluate(d=>{const code=new Function("modifier","getOwner",d+";return {draftForm,scopeFor,readDraft,visibleEditor,clearDraft};");window.D=code(fn=>fn,()=>({lookup:()=>({id:42})}));window.scope=D.scopeFor({},9);D.draftForm(document.querySelector("form"),[scope,"weigh",true]);},draft);
await mount();await p.locator("[name=seat]").fill("15");await p.waitForTimeout(30);
assert.equal(await p.evaluate(()=>D.readDraft(scope,"weigh").seat),"15");
assert.ok(await p.evaluate(()=>D.visibleEditor(document.body,true)));
assert.equal(await p.evaluate(()=>D.readDraft(scope.replace(":42:",":43:"),"weigh")),null);
assert.equal(await p.evaluate(()=>D.readDraft(scope,"weigh").photo),undefined);
await p.reload();await mount();await p.getByText("Khôi phục bản nháp").click();await p.waitForTimeout(50);
assert.equal(await p.locator("[name=seat]").inputValue(),"15");
await p.evaluate(()=>D.clearDraft(document.querySelector("form")));
assert.equal(await p.evaluate(()=>D.readDraft(scope,"weigh")),null);
assert.equal(await p.evaluate(()=>D.visibleEditor(document.body,true)),false);
console.log("PASS drafts: tab recovery, account isolation, no files, guard, clearing.");
}finally{await b.close();}
})().catch(e=>{console.error(e);process.exit(1)});
