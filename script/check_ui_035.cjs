// Reproducible responsive checks: native CSS nesting requires recent Chromium.
// Run with Playwright Chromium installed; the measurement checks also run without a browser.
const fs=require("node:fs"),assert=require("node:assert/strict");
const css=fs.readFileSync(__dirname+"/../assets/stylesheets/sorae-giai-dau.scss","utf8");
const {createCanvas}=require("@napi-rs/canvas");
const ctx=createCanvas(1,1).getContext("2d");
const widths=[320,360,375,390,430,768,1024,1366];
const measure=(str,size)=>{ctx.font="bold "+size+"px Arial";return ctx.measureText(str).width;};
for(const w of widths){
  // Conservative allowance for Discourse and inner panel gutters.
  const available=w-40;
  const cols=w<=374||available<320?1:available<780?2:3;
  const inner=(available-(cols-1)*12)/cols-30;
  const weightWidth=available<1100?inner:(inner-8)*.65;
  assert.ok(measure("1.000 kg",w<=640?20:23.2)<=weightWidth,"weight at "+w);
  assert.ok(measure("3.000.000 kg",w<=640?20:23.2)<=weightWidth,"total at "+w);
  assert.ok(measure("7.000.000",16)<=inner-12,"prize at "+w);
  assert.ok(measure("999,999 kg",12)<=84-8,"seat weight at "+w);
}
console.log("PASS 035: font measurements at "+widths.join(", ")+" px (not a browser rendering test).");
assert.match(css,/grid-template-columns:repeat\(3,minmax\(0,1fr\)\)/);
assert.match(css,/@container \(min-width: 320px\) and \(max-width: 779px\)/);
assert.match(css,/@media\(max-width:374px\)/);
if(process.argv.includes("--measure-only"))process.exit(0);
const {chromium}=require("playwright");
const titles=["Giải Nhất: Cá chép lớn nhất","Giải Nhì: Cá chép nhỏ nhất","Giải Ba: Nhiều cá nhất","Cá lên đầu tiên","Tổng trọng lượng lớn nhất","Giải khuyến khích"];
const cards=titles.map((t,i)=>`<article class="sl-award" data-kind="biggest"><div class="sl-award-head"><span>🏆 ${t}</span><span>Tạm thời</span></div><div class="sl-award-main"><div><span>Ô câu</span><strong>45</strong></div><div><span>Trọng lượng</span><strong>${i===4?"3.000.000 kg":"999,999 kg"}</strong><small>11:20 Cá chép</small></div></div><div class="sl-prize">7.000.000 đ</div><details class="sl-award-tools"><summary>⚙ Quản lý giải thưởng</summary></details></article>`).join("");
const seats=Array.from({length:45},(_,i)=>`<div class="sl-seat-tile" data-state="active"><button class="sl-seat sl-seat-v3"><strong>${i+1}</strong><span class="sl-seat-rank">🥇 1</span><span class="sl-seat-metric">999,999 kg</span></button></div>`).join("");
const fixture=`<div class="sorae-live" data-view="manage"><section class="sl-panel sl-seat-panel"><h2>Sơ đồ 45 ô câu</h2><div class="sl-seats sl-seats-v3 sl-seats-compact" data-mode="max">${seats}</div></section><section class="sl-award-section"><div class="sl-awards">${cards}</div></section><section class="sl-panel"><form class="sorae-correction-form"><div class="sorae-correction-grid"><label>Giờ cân<span class="sorae-datetime"><input type="hidden"><input type="date"><select><option>12</option></select><span>:</span><select><option>30</option></select></span></label></div><details class="sl-correction-photos" open><summary>Ảnh minh chứng (tùy chọn)</summary><div class="sl-photo-chooser"><label class="sl-photo-pick">Chụp ảnh<input type="file"></label><label class="sl-photo-pick">Chọn ảnh từ máy<input type="file"></label></div></details></form></section></div>`;
(async()=>{
 const browser=await chromium.launch({headless:true});
 try{
   for(const theme of ["light","dark"]){
     const page=await browser.newPage({colorScheme:theme});
     for(const w of widths){
       await page.setViewportSize({width:w,height:850});
       await page.setContent(`<meta name="viewport" content="width=device-width, initial-scale=1"><style>html{font-size:16px}body{font:16px Arial;margin:16px;--primary:#222;--secondary:#fff;--tertiary:#2574af;--primary-low:#ccc;--primary-very-low:#eee;--primary-medium:#888}*,*:before,*:after{box-sizing:border-box} ${css.replace(/^\s*\/\/.*$/gm,"")}</style>${fixture}`);
       const metrics=await page.evaluate(()=>({overflow:document.documentElement.scrollWidth>innerWidth,columns:getComputedStyle(document.querySelector(".sl-awards")).gridTemplateColumns.split(" ").length,sectionWidth:document.querySelector(".sl-award-section").clientWidth,clipped:[...document.querySelectorAll(".sl-award-main strong,.sl-seat-metric,.sl-prize")].filter(x=>x.scrollWidth>x.clientWidth+1).map(x=>x.textContent)}));
       const expected=w<=374||metrics.sectionWidth<320?1:metrics.sectionWidth<780?2:3;
       assert.equal(metrics.columns,expected,theme+" "+w+" columns");
       assert.equal(metrics.overflow,false,theme+" "+w+" page overflow");
       assert.deepEqual(metrics.clipped,[],theme+" "+w+" clipped metrics");
     }
     await page.close();
   }
   console.log("PASS 035: browser fixture 8 widths x 2 themes.");
 }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
