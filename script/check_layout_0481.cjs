// Run with Chromium + Playwright, using the actual hotfix CSS and representative
// rendered template markup. Not a replacement for integrated Discourse testing.
const fs=require("fs"),path=require("path"),assert=require("node:assert/strict");

const live=path.resolve(__dirname,".."),manager=path.resolve(process.argv[2]||path.join(live,"../sorae-manager-04271"));
const read=(p)=>fs.readFileSync(p,"utf8");
const lc=read(path.join(live,"assets/stylesheets/sorae-giai-dau.scss")).split("/* 0.1.48.1:")[1].split("*/").slice(1).join("*/");
const mc=read(path.join(manager,"assets/stylesheets/sorae-manager.scss")).split("/* 0.4.27.1:")[1].split("*/").slice(1).join("*/");
const gift=read(path.join(live,"assets/javascripts/discourse/components/sorae-gifts.gjs"));
const fish=read(path.join(live,"assets/javascripts/discourse/components/sorae-live-board.gjs"));
const board=read(path.join(live,"assets/javascripts/discourse/components/sorae-giai-dau-board.gjs"));
const route=read(path.join(live,"assets/javascripts/discourse/routes/sorae-manager-events.js"));
const control=read(path.join(manager,"assets/javascripts/discourse/components/sorae-manager.gjs"));
assert(gift.includes('class="sl-public-gift-info"')&&gift.includes('class="sl-public-chevron"'));
assert(fish.includes('class="sl-public-chevron"'));
assert(!control.includes('ajax("/giai-dau.json"'));
assert.equal((control.match(/ajax\("\/giai-dau\/list.json"/g)||[]).length,2);
assert(control.includes('managerEventsPath+"&create=true"')&&board.includes('this.args.model.open_create')&&board.includes('this.managerHome+"&tab=live"'));
assert(route.includes('create && data.can_create && !trash'));
assert(!control.includes('>✎ Đổi tên / địa chỉ</button>')&&control.includes('sm481-plan-duration'));
const source=route.replace(/^import .*;\s*$/gm,"").replace("export default class","class");
let call;
const fakeAjax=(url,o)=>{call={url,...o.data};return Promise.resolve({can_create:true,manager_context:true})};
const R=new Function("DiscourseRoute","ajax",source+"\nreturn SoraeManagerEventsRoute;")(class{},fakeAjax);
const html=`<meta name="viewport" content="width=device-width, initial-scale=1"><style>
*{box-sizing:border-box}body{margin:0;font:16px system-ui;color:#eee;background:#191919;--primary:#eee;--primary-low:#34383c;--primary-very-low:#24292c;--primary-medium:#aaa;--success:#6ccfa1;--secondary:#20252b}
main{margin:12px;padding:10px;border:1px solid #333;max-width:1050px}details>summary::before{content:"▶";display:inline-block}details>summary::after{content:"";display:block}
.sl-public-gift-group{border-bottom:1px solid #555;padding:.4rem 0}.sl-gift-seat{background:#383838;min-width:2.7rem;min-height:2.5rem;display:inline-grid;place-items:center}
.sl-public-fish-v47{border:1px solid #333;padding:.6rem .7rem;margin:.3rem 0}.sl-public-fish-title{display:flex;flex-wrap:wrap;gap:.35rem}.sl-public-fish-meta{display:flex;gap:.6rem}.sl-public-fish-row summary small{grid-column:1/-1}
.sm-row{display:flex;align-items:center;justify-content:space-between;gap:.65rem;padding:.55rem 0;border-bottom:1px solid #444}.sm-row>div{min-width:0;flex:1}.sm-row small{display:block}.sm-config-group{border:1px solid #444;padding:.5rem}.sm0411-menu{position:relative}.sm0411-menu>div{position:absolute;top:100%;inset-inline-end:0;background:#222;border:1px solid #666;min-width:10.5rem}.sm0411-menu>div>button{display:block;width:100%;white-space:normal}.sm0491-plan-group-actions{display:flex;gap:.3rem}.sm-title{display:flex;justify-content:space-between;align-items:center}.btn{padding:.3rem .5rem}.sm0491-plan-price{white-space:nowrap}.sm0491-plan-group .sm0411-menu>div{z-index:4}
${lc}
${mc}
</style><main class="sorae-live"><h3>Rung & quà</h3>
<details class="sl-public-gift-group"><summary><span class="sl-gift-seat"><strong>Ô 130</strong><small>Lượt cũ</small></span><span class="sl-public-gift-info"><strong>48 phần · 1 con gà trống rất dài để kiểm tra xuống dòng</strong><small>Đã trao 48 · Chờ trao 0</small></span><span class="sl-public-chevron"></span></summary><div class="sl-public-gift-group-detail">Lượt cũ chưa xác định giờ</div></details>
<details class="sl-public-fish-row sl-public-fish-v47"><summary><span class="sl-public-fish-title"><strong>Ô 130</strong><small>Chưa ghi loại cá</small><small>Mới nhất</small></span><strong class="sl-public-fish-metric">1 con · Chưa cân</strong><span class="sl-public-fish-meta"><small>10:54</small><small>Đủ điều kiện chung</small><span class="sl-public-chevron"></span></span></summary><div class="sl-public-fish-detail">Xem chi tiết</div></details>
<details class="sl-public-fish-row sl-public-fish-v47"><summary><span class="sl-public-fish-thumb" style="background:#348"></span><span class="sl-public-fish-title"><strong>Ô 1</strong><small>Cá chép</small></span><strong class="sl-public-fish-metric">53 kg</strong><span class="sl-public-fish-meta"><small>04:51</small><small>Đủ điều kiện chung</small><span class="sl-public-chevron"></span></span></summary><div class="sl-public-fish-detail">Xem chi tiết</div></details></main>
<main class="sm-shell"><div class="sm481-stat-grid"><div><small>Tổng số ô câu</small><strong>130 ô</strong></div><div><small>Nhắc trước khi hết ca</small><strong>15 phút</strong></div></div><div class="sm481-event-stats"><div><small>Sắp diễn ra</small><strong>12</strong></div><div><small>Đang diễn ra / chờ tổng kết</small><strong>0</strong></div><div><small>Đã kết thúc</small><strong>7</strong></div></div>
<details open class="sm-config-group sm0491-plan-group sm481-plan-group"><summary><span class="sm481-group-chevron"></span><strong>Ngày thả cá</strong><small>3 ca</small></summary><div class="sm-title sm0491-plan-heading"><div class="sm0491-plan-group-actions"><button class="btn">＋ Ca câu</button><details class="sm0411-menu"><summary>⋯</summary><div><button>Sửa nhóm</button><button>Xóa nhóm</button></div></details></div></div>
<div class="sm-row sm0491-plan-row sm481-plan-row"><span class="sm481-plan-duration">23h 59p</span><div class="sm0491-plan-info"><strong>Ca câu tên rất dài cần xuống dòng trên điện thoại</strong><small data-active="true">● Đang bán</small></div><b class="sm0491-plan-price">100.000.000đ</b><details class="sm0411-menu"><summary>⋯</summary><div><button>Chỉnh sửa / chuyển nhóm</button><button>Tạm ngừng bán</button></div></details></div></details></main>`;
(async()=>{let data=await new R().model({pond_id:"17",create:true});assert(data.open_create);assert.equal(call.url,"/giai-dau/list.json");assert.equal(call.manager_pond_id,"17");assert.equal((await new R().model({pond_id:"17",create:true,trash:true})).open_create,false);
assert(lc.includes("grid-template-areas:\"seat info arrow\"")&&lc.includes("content:none!important")&&lc.includes("@media(max-width:420px)"));
assert(mc.includes("grid-template-areas:\"duration info menu\"")&&mc.includes("@media(max-width:650px)")&&mc.includes("content:none!important"));
for(const width of [320,375,390,430,768,1024,1440]){
  const content=width-68, giftFixed=width<=420?3.1*16+.85*16+2*.35*16:3.6*16+16+2*.55*16;
  const planFixed=width<=650?3*16+2.5*16+2*.4*16:3.25*16+2.6*16+7.5*16+3*.5*16;
  assert(content-giftFixed>80&&content-planFixed>80, "insufficient flexible width "+width);
}
console.log("PASS static: routes, create guards, marker reset, explicit grid areas, width budget at 320/375/390/430/768/1024/1440");
if(process.env.STATIC_ONLY==="1")return;
const {chromium}=require("playwright");
const browser=await chromium.launch({executablePath:process.env.CHROMIUM||"/usr/bin/chromium",headless:true,args:["--no-sandbox"]});
try{for(const width of [320,375,390,430,768,1024,1440]){
const p=await browser.newPage({viewport:{width,height:900}}); await p.setContent(html);
const fit=async()=>assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1),"horizontal overflow "+width);
await fit();
const geom=await p.locator(".sl-public-gift-group > summary").evaluate(s=>{let [a,b,c]=s.children;let ar=a.getBoundingClientRect(),br=b.getBoundingClientRect(),cr=c.getBoundingClientRect();return {badge:ar.width,order:ar.right<=br.left&&br.right<=cr.left,pseudo:getComputedStyle(s,"::before").display}});
assert(geom.badge<75&&geom.order&&geom.pseudo==="none",JSON.stringify(geom)+" "+width);
await p.locator(".sl-public-gift-group > summary").click();assert(await p.locator(".sl-public-gift-group").evaluate(d=>d.open));
await p.locator(".sl-public-fish-v47 > summary").first().click();assert(await p.locator(".sl-public-fish-v47").first().evaluate(d=>d.open));
await p.locator(".sm0491-plan-group-actions .sm0411-menu > summary").click();await fit();assert(await p.locator(".sm0491-plan-group-actions .sm0411-menu > div").evaluate(x=>{let r=x.getBoundingClientRect();return r.left>=0&&r.right<=innerWidth}));
await p.locator(".sm0491-plan-group-actions .sm0411-menu > summary").click();await p.locator(".sm481-plan-row .sm0411-menu > summary").click();await fit();assert(await p.locator(".sm481-plan-row .sm0411-menu > div").evaluate(x=>{let r=x.getBoundingClientRect();return r.left>=0&&r.right<=innerWidth}));
console.log("PASS Chromium",width);await p.close();}
}finally{await browser.close()}})().catch(e=>{console.error(e);process.exitCode=1});
