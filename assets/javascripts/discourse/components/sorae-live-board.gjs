import { timeFields } from "../lib/sorae-time";
import { draftForm, scopeFor, clearDraft, visibleEditor } from "../lib/sorae-drafts";
import { sectionNav } from "../lib/sorae-section-nav";
import Privacy from "./sorae-privacy";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";

const formatKg = (g) => g == null ? "—" : (g / 1000).toLocaleString("vi-VN", { maximumFractionDigits: 3 }) + " kg";
const formatTime = (iso) => iso ? new Date(iso).toLocaleTimeString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh", hour: "2-digit", minute: "2-digit" }) : "";

import { compressPhoto } from "../lib/sorae-photo";
import TournamentMedia from "./sorae-tournament-media";
import ShareTournament from "./sorae-share-tournament";
import RulesContent from "./sorae-rules-content";
import PrizePhoto from "./sorae-prize-photo";
import ChangeLog from "./sorae-change-log";
import SpontaneousGifts from "./sorae-spontaneous-gifts";
import { uploadWeighing } from "../lib/sorae-upload-progress";
import Gifts from "./sorae-gifts";
import TournamentQR from "./sorae-tournament-qr";

export default class LiveBoard extends Component {
  @tracked metricKey="";
  @tracked listMode=false;
  @tracked screen="auto";
  @tracked seconds=20;
  @tracked slide=0;
  @tracked hiddenTools=false;
  @tracked excluded=[];
  @tracked flash=[];
  @tracked notice="";
  @tracked preview=false;
  queue=[];
  tickAt=0;
  hideAt=0;

  get metrics(){
    const out=[];
    if(this.display.fish_count)out.push({key:"fish",title:"Đầu cá",value:s=>s.count??0});
    for(const g of this.data.gifts||[]){
      if(g.seat_totals)out.push({key:"gift"+g.id,title:g.title+" · đã trao",value:s=>g.seat_totals[s.number]?.delivered??0});
    }
    for(const award of this.awards){
      const rows=this.data.standings?.[award.key];
      if(!rows)continue;
      const clock=["first","last"].includes(award.kind);
      const unit=award.isCount?"con":clock?"giờ":award.kind==="smallest"?"g":"kg";
      const values=new Map(rows.map(r=>[r.seat,award.isCount?r.fish_count:clock?formatTime(r.time):unit==="g"?r.weight_grams:(r.weight_grams/1000).toLocaleString("vi-VN",{maximumFractionDigits:3,useGrouping:false})]));
      out.push({key:"award"+award.key,title:award.title+" ("+unit+")",rows,leader:award.result?.seat,value:s=>values.get(s.number)??"—"});
    }
    if(this.display.booked)out.push({key:"occupancy",title:"Chỗ ngồi",value:s=>s.reserved?"Đặt":s.occupied?"Có khách":"Trống"});
    if(this.display.sessions)out.push({key:"session",title:"Hết ca",value:s=>s.session_clock||"—"});
    if(!out.length)out.push({key:"seat",title:"Ô câu",value:s=>s.reserved?"Đặt":s.occupied?"Có khách":"—"});
    return out.map(m=>({...m,active:m.key===this.metricKey||(!out.some(v=>v.key===this.metricKey)&&m===out[0])}));
  }
  get currentMetric(){return this.metrics.find(m=>m.active);}
  get displayRanks(){return this.listMode&&this.currentMetric.rows;}
  get gridRows(){
    const m=this.currentMetric;
    let seats=this.visibleSeats;
    if(this.listMode&&m.rows){
      const lookup=new Map(seats.map(s=>[s.number,s]));
      seats=m.rows.map((r,i)=>({...lookup.get(r.seat),position:i+1})).filter(s=>s.number);
    }
    return seats.map(s=>{
      const value=m.value(s);
      return {...s,value,code:String(s.number).padStart(2,"0"),muted:value===0||value==="—",
        leader:m.leader===s.number,recent:this.flash.includes(s.number),
        hint:"Ô "+s.number+" · "+m.title+" "+value};
    });
  }
  get seatSummary(){
    const seat=this.currentSeat;
    return this.metrics.map(m=>({label:m.title,value:m.value(seat)})).concat((this.data.gifts||[]).filter(g=>g.seat_totals).map(g=>({label:g.title+" · đã duyệt",value:g.seat_totals[seat.number]?.approved??0})));
  }
  @action chooseMetric(key){this.metricKey=key;this.listMode=false;}
  @action switchList(){this.listMode=!this.listMode;}
  @action async switchView(){
    if(this.busy||this.hasOpenEditor){this.error="Hãy lưu hoặc đóng biểu mẫu trước khi chuyển chế độ.";return;}
    this.busy=true;
    try{
      const preview=!this.preview;
      const result=await ajax("/giai-dau/"+this.data.id+".json",{data:{tv:preview?"true":"false"}});
      this.sequence++;
      this.preview=preview;this.args.onPreview?.(preview);this.data=result;this.activeSeat=null;this.lastId=result.latest_id||0;
      this.queue=[];this.notice="";this.flash=[];this.seen=new Set((result.history||[]).map(r=>r.id));this.seatSearch="";this.seatFilter="all";
    }catch{this.error="Không tải được chế độ xem.";}finally{this.busy=false;}
  }
  get canSwitch(){return this.data.can_manage||this.preview;}
  get viewLocked(){return this.busy||this.showWeigh||this.activeSeat||this.correction;}
  get tvDeck(){
    const pages=[{key:"main",label:"Tổng hợp",main:true}];
    const add=(key,title,items,size,grid=false)=>{
      for(let i=0;i<items.length;i+=size){
        const label=title+(items.length>size?" · "+(i/size+1)+"/"+Math.ceil(items.length/size):"");
        pages.push({key:key+i,label,grid,items:items.slice(i,i+size)});
      }
    };
    if(this.showAwards)add("a","Giải thưởng",this.awards.map(a=>({title:a.title,info:a.result?"Ô "+a.result.seat:"Chờ kết quả",score:a.result?(a.manual?a.result.recipient:a.isCount?a.result.fish_count+" cá":a.result.weight_label):"—",sub:a.prize})),4);
    add("g","Rung và quà",(this.data.gifts||[]).slice().sort((a,b)=>Number(b.status==="Đang diễn ra")-Number(a.status==="Đang diễn ra")).map(g=>({title:g.title,info:g.status,score:g.remaining!=null?"Còn "+g.remaining+" / "+g.stock:g.reward,sub:g.delivered!=null?"Đã trao "+g.delivered+" · "+g.reward:""})),4);
    add("s","Rung đột xuất",(this.data.spontaneous_gifts||[]).filter(g=>!g.cancelled).map(g=>({title:g.title,info:"Ô "+g.seat,score:g.value||"Đã ghi nhận"})),4);
    if(this.showSeats){
      if(this.display.fish_count)add("f","Đầu cá theo ô",this.data.seats.map(s=>({title:"Ô "+s.number,score:s.count})),40,true);
      for(const m of this.metrics.filter(m=>m.rows?.length)){
        add(m.key+"-","Xếp hạng · "+m.title,m.rows.slice(0,10).map((r,i)=>({title:"#"+(i+1),info:"Ô "+r.seat,score:m.value({number:r.seat})})),10);
      }
    }
    return pages.map(p=>({...p,enabled:!this.excluded.includes(p.key)}));
  }
  @action revealPrivacy(){
    const panel=document.querySelector("#sorae-privacy-settings details");
    if(panel){panel.open=true;panel.scrollIntoView({block:"center"});}
  }
  get tvStorage(){return "sorae:tv:17:"+this.data.id;}
  loadTV(){
    if(!this.tv)return;
    try{
      const v=JSON.parse(localStorage.getItem(this.tvStorage)||"{}");
      if(["fixed","auto","rotate"].includes(v.screen))this.screen=v.screen;
      if([10,15,20,30].includes(v.seconds))this.seconds=v.seconds;
      if(Array.isArray(v.excluded))this.excluded=v.excluded.filter(key=>typeof key==="string"&&key!=="main");
      if(this.fixedTV)this.pin=v.pin;
    }catch{ /* Local preferences are optional. */ }
  }
  saveTV(){
    try{localStorage.setItem(this.tvStorage,JSON.stringify({seconds:this.seconds,screen:this.screen,excluded:this.excluded,pin:this.pin}));}catch{ /* Continue in memory. */ }
  }
  @tracked pin="main";
  get rotatingTV(){return this.screen==="rotate";}
  get intervals(){return [10,15,20,30].map(n=>({n,active:this.seconds===n}));}
  get fixedTV(){return this.screen==="fixed";}
  get playlist(){return this.tvDeck.filter(p=>p.enabled);}
  get currentPage(){const list=this.playlist;return this.fixedTV?(list.find(p=>p.key===this.pin)||list[0]):list[this.slide%list.length];}
  @action changeSlide(e){this.pin=e.target.value;this.screen="fixed";this.tickAt=this.now;this.saveTV();}
  @action changeScreen(e){this.screen=e.target.value;this.pin="main";this.slide=0;this.tickAt=this.now;this.saveTV();}
  @action intervalChange(e){this.seconds=Number(e.target.value);this.saveTV();}
  @action changeModule(key){this.excluded=this.excluded.includes(key)?this.excluded.filter(k=>k!==key):[...this.excluded,key];this.slide=0;this.saveTV();}
  @action showTools(){this.hiddenTools=false;this.hideAt=Date.now()+5000;}
  tickDisplay(){
    if(this.now>=this.flashUntil&&this.flash.length)this.flash=[];
    if(this.now>=(this.noticeUntil||0)&&(this.queue.length||this.notice)){
      this.notice=this.queue.shift()||"";this.noticeUntil=this.now+5000;
    }
    if(!this.tv)return;
    if(this.now>=this.hideAt&&!document.querySelector(".sl-tv-tools:focus-within,.sl-tv-tools details[open]"))this.hiddenTools=true;
    if(!this.tickAt)this.tickAt=this.now;
    if(this.screen!=="fixed"&&this.now-this.tickAt>=1000*(this.screen==="auto"&&this.slide===0?30:this.seconds)){
      this.slide=(this.slide+1)%this.playlist.length;
      this.tickAt=this.now;
    }
  }
  notifyChanges(old,next){
    const changes=new Map();
    const append=(seat,text)=>{
      if(!seat)return;
      if(!changes.has(seat))changes.set(seat,[]);
      changes.get(seat).push(text);
    };
    for(const r of [...(next.history||[])].reverse()){
      if(next.latest_id&&!r.voided&&r.id>(old.latest_id||0)&&!this.seen.has(r.id)){
        this.seen.add(r.id);append(r.seat,r.weight_grams?formatKg(r.weight_grams):"+1 cá");
      }
    }
    if(next.latest_id>old.latest_id&&next.latest_seat&&!changes.has(next.latest_seat))append(next.latest_seat,"Vừa báo cá");
    for(const award of next.awards||[]){
      const r=award.result, prev=old.awards?.find(a=>a.key===award.key)?.result;
      if(r&&["biggest","smallest"].includes(award.kind)&&prev&&(award.kind==="biggest"?r.weight_grams>prev.weight_grams:r.weight_grams<prev.weight_grams)){
        append(r.seat,award.title+" · "+formatKg(r.weight_grams));
      }
    }
    for(const gift of next.gifts||[]){
      const before=old.gifts?.find(g=>g.id===gift.id);
      if(!before)continue;
      if(before.remaining>0&&gift.remaining===0)this.queue.push(gift.title+" · Đã hết");
      if(!before.seat_totals)continue;
      for(const [seat,total] of Object.entries(gift.seat_totals||{})){
        const delta=total.delivered-(before.seat_totals[seat]?.delivered||0);
        if(delta>0)append(Number(seat),"Đã trao "+delta+" · "+gift.title);
      }
    }
    for(const g of next.spontaneous_gifts||[]){
      if(g.delivered&&!g.cancelled&&!old.spontaneous_gifts?.some(prev=>prev.id===g.id&&prev.delivered))append(g.seat,"Đã trao "+g.title);
    }
    if(changes.size){this.flash=[...changes.keys()];this.flashUntil=this.now+5000;}
    for(const [n,parts] of changes)this.queue.push("Ô "+n+" · "+parts.join(" · "));
  }

  @tracked data;
  @tracked busy = false;
  @tracked activeAwardKey = null;
  @tracked correction = null;
  @tracked error = "";
  @tracked sync_error = false;
  @tracked now = Date.now();
  @tracked activeSeat = null;
  @tracked draftCount = 0;
  @tracked sound = false;
  @tracked selectedFile = "";
  @tracked photoData = "";
  @tracked photoInfo = "";
  @tracked photoBusy = false;
  @tracked photoError = "";
  @tracked showWeigh = false;
  @tracked draftSeat = null;
  @tracked sessionMode = "";
  @tracked sessionStart = "";
  @tracked sessionEnd = "";
  @tracked alertSound = false;
  @tracked tvTheme = "auto";
  @action changeTVTheme(event) { this.tvTheme = event.target.value; }
  get draftScope(){return scopeFor(this,this.data.id);}
  get activeSeatKey(){return "seat-"+this.activeSeat+"-"+(this.sessionMode||"session");}
  get receiveKey(){return "receive-"+this.activeSeat;}
  get reserveKey(){return "reserve-"+this.activeSeat;}
  get moveKey(){return "move-"+this.activeSeat;}
  get correctionKey(){return "correction-"+this.correction?.id;}
  get warningCount(){return this.alertSeats.filter(s=>s.session_state==="urgent"||s.session_state==="soon").length;}
  get expiredCount(){return this.alertSeats.filter(s=>s.expired).length;}
  get closedEvent(){return this.isFinished || this.data.status==="cancelled" || this.isSettling;}
  get mainSeatLabel(){return this.closedEvent?"Suất đã đặt":this.isOpen?"Đã nhận ô":"Đang câu";}
  get mainSeatCount(){return this.closedEvent?this.data.manual_count:this.data.occupied_count;}
  get tvAwards(){return this.awards.slice(0,4).map(a=>({...a,weighClock:formatTime(a.result?.weight_grams == null && a.result?.caught_at ? a.result.caught_at : a.result?.weighed_at)}));}
  get tvMoreAwards(){return Math.max(0,this.awards.length-4);}
  get tvRanking(){return this.ranking.slice(0,this.showMost?3:5);}
  get tvCountRanking(){return this.countRanking.slice(0,3);}
  get tvRecent(){return this.history.slice(0,4);}
  get tvGifts(){return (this.data.gifts||[]).slice().sort((a,b)=>Number(b.status==="Đang diễn ra")-Number(a.status==="Đang diễn ra")).slice(0,2).map(g=>({...g,limited:g.stock!==null&&g.stock!==undefined}));}
  get tvMoreGifts(){return Math.max(0,(this.data.gifts||[]).length-2);}
  get tvSpontaneous(){return (this.data.spontaneous_gifts||[]).filter(g=>!g.cancelled).slice(-1);}
  get tvHasGift(){return this.tvGifts.length||this.tvSpontaneous.length;}
  get tvHasResults(){return this.showRanking||this.showHistory;}
  get tvRankingHeading(){return this.showMost?"Xếp hạng & số cá":"Xếp hạng";}
  // Display density only: ranking, awards, eligibility and the API are unchanged.
  get tvAwardDensity(){return this.tvAwards.length>2?"compact":"large";}
  get tvRankDensity(){
    const n=this.tvRanking.length+(this.showMost?this.tvCountRanking.length:0);
    return n>4?"compact":n>2?"normal":n===1?"single":"large";
  }
  get tvRecentDensity(){return this.tvRecent.length>2?"normal":this.tvRecent.length===1?"single":"large";}
  get tvClockDensity(){return /^\d{2}:\d{2}:\d{2}$/.test(this.timer)?"large":"compact";}

  get tvExit(){const u=new URL(window.location.href);u.searchParams.delete("tv");return u.pathname+u.search;}
  get seatStartLabel(){return (this.currentSeat?.session_starts_at||"").replace("T"," · ").replace(/^(\d{4})-(\d{2})-(\d{2})/,"$3/$2/$1");}
  get seatEndLabel(){return (this.currentSeat?.session_ends_at||"").replace("T"," · ").replace(/^(\d{4})-(\d{2})-(\d{2})/,"$3/$2/$1");}
  get hasOpenEditor(){return this.showManage && (this.showWeigh||this.activeAwardKey||this.correction||this.activeSeat||visibleEditor(document.querySelector(".sorae-giai-dau")));}
  canApplyRefresh(force){return !(this.showManage && (force?visibleEditor(document.querySelector(".sorae-giai-dau"),true):this.hasOpenEditor));}
  @action refreshPrivacy(){return this.refresh(true);}
  @tracked showReservation = false;
  @tracked seatSearch = "";
  @tracked seatFilter = "all";
  @tracked receiveOpen = false;
  @tracked moveOpen = false;
  @tracked seatHistoryOpen = false;
  @tracked uploadProgress = null;
  @tracked uploadFailed = false;
  weighOptions = [];
  weighKey = null;
  get countOnly(){return this.data.recording_mode==="count";}
  get weightRequired(){return !this.countOnly && this.data.recording_mode!=="flexible";}
  get canBatch(){return !this.weightRequired;}
  get showWeightRanking(){return this.showRanking && this.data.competition && !this.countOnly;}
  get showTotalWeight(){return this.display.total_weight && !this.countOnly;}
  get display() { return this.data.display || {}; }
  get showAwards() { return this.data.competition && this.display.awards; }
  get showRanking() { return this.display.ranking && (this.data.competition || this.data.show_most); }
  get showSeats() { return this.display.seats; }
  get showHistory() { return this.display.history; }
  get canShare() { return Boolean(this.data.share_path); }
  get sharePath() { return this.data.share_path; }
  get visibleSeats() {
    return this.seats.filter(s=>(!this.seatSearch || String(s.number).padStart(2,"0").includes(this.seatSearch)||s.angler_label?.toLowerCase().includes(this.seatSearch.toLowerCase())) &&
      (this.seatFilter==="all" || (this.seatFilter==="empty"&&!s.occupied&&!s.reserved) ||
      (this.seatFilter==="occupied"&&s.occupied) || (this.seatFilter==="reserved"&&s.reserved) ||
      (this.seatFilter==="expired"&&s.expired) || (this.seatFilter==="fish"&&s.count)));
  }
  @action searchSeat(e) { this.seatSearch=e.target.value.trim(); }
  @action filterSeat(e) { this.seatFilter=e.target.value; }
  @action toggleReceive() { this.receiveOpen=!this.receiveOpen; }
  @action toggleMove() { this.moveOpen=!this.moveOpen; }
  @action toggleSeatHistory() { this.seatHistoryOpen=!this.seatHistoryOpen; }
  get canMove() { return this.canManageSeats && (this.currentSeat?.reserved || (this.currentSeat?.occupied && !this.data.competition)); }
  @action moveSeat(e) {
    e.preventDefault();
    const draftElement=e.currentTarget;
    if(!this.canMove) return;
    const target=Number(new FormData(e.currentTarget).get("target_seat"));
    if(!target || !window.confirm(`Chuyển sang ô ${target}?`)) return;
    const seat=this.currentSeat.number, seat_action=this.currentSeat.reserved?"move_reservation":"move";
    this.perform(async()=>{await ajax(`/giai-dau/${this.data.id}/seat-status.json`,{type:"POST",data:{seat,seat_action,target_seat:target}});clearDraft(draftElement); this.activeSeat=target;this.moveOpen=false;});
  }
  get progressPercent() { const p=this.uploadProgress;return p?.stage==="processing"||p?.stage==="done"?100:p?.total?Math.min(100,Math.floor(p.loaded/p.total*100)):0; }
  get progressLabel() { return this.uploadFailed?"Chưa xác nhận lưu – hãy thử lại":({upload:"Đang tải dữ liệu",processing:"Đã truyền dữ liệu – máy chủ đang lưu ảnh và kết quả",done:"Đã lưu thành công"})[this.uploadProgress?.stage]; }
  get progressBytes() {const p=this.uploadProgress;return p?.total?`${Math.round(p.loaded/1024)} / ${Math.round(p.total/1024)} KB dữ liệu gửi`:""; }
  get progressSpeed() { const p=this.uploadProgress;return p?.stage==="upload"&&p.speed?`${(p.speed/1024).toFixed(1)} KB/s`:"—"; }
  get progressETA() { const p=this.uploadProgress;return p?.stage==="upload"&&p.speed&&p.total?`${Math.ceil((p.total-p.loaded)/p.speed)} giây`:"—"; }

  alerted = new Set();
  photoSequence = 0;
  sequence = 0;
  lastId = null;
  offset = 0;
  context = null;

  constructor(...args) {
    super(...args);
    this.data = this.args.item;
    this.draftCount = this.data.manual_count;
    this.offset = Date.parse(this.data.server_now) - Date.now();
    this.lastId = this.data.latest_id || 0;
    this.loadTV();
    this.seen=new Set((this.data.history||[]).map(r=>r.id));
    this.showTools();
    this.poll = setInterval(() => this.refresh(), 10000);
    this.clock = setInterval(() => { this.now = Date.now(); this.tickDisplay(); this.checkSessionAlerts(); }, 1000);
  }

  willDestroy() {
    super.willDestroy();
    clearInterval(this.poll);
    clearInterval(this.clock);
    this.sequence++;
    this.photoSequence++;
    this.context?.close()?.catch(() => {});
  }

  get seatReportPath() { return this.reportPath + "?kind=seats"; }
  get giftReportPath() { return this.reportPath + "?kind=gifts"; }
  get reportPath() { return `/giai-dau/${this.data.id}/report.csv`; }
  get tv() { return this.args.tv; }
  get detailLink() { return this.data.public_path || `/giai-dau?id=${this.data.id}`; }
  get tvLink() { const path=this.sharePath || this.detailLink; return path + (path.includes("?") ? "&" : "?") + "tv=true"; }
  get isOpen() { return this.data.status === "open"; }
  get isRunning() { return this.data.status === "running"; }
  get isFinished() { return this.data.status === "finished"; }
  get isSettling() { return this.data.status === "settling"; }
  get canSeatReport() { return this.canReport; }
  get showGiftSection() { return this.showManage || Boolean(this.data.gifts?.length || this.data.spontaneous_gifts?.length); }
  get showGalleryLink() { return this.showManage || Boolean(this.data.award_photos?.length); }
  @action toggleReservation() { this.showReservation = !this.showReservation; }
  @action reserveSeat(event) {
    event.preventDefault();
    const draftElement=event.currentTarget;
    if (!this.canManageSeats || !this.currentSeat || this.currentSeat.occupied) { return; }
    const data = Object.fromEntries(new FormData(event.currentTarget));
    data.seat=this.currentSeat.number; data.seat_action="reserve";
    this.perform(async () => { await ajax(`/giai-dau/${this.data.id}/seat-status.json`,{type:"POST",data}); clearDraft(draftElement); this.showReservation=false; });
  }
  @action unreserveSeat() {
    if (!this.canManageSeats || !this.currentSeat?.reserved || !window.confirm("Hủy giữ ô? Điều chỉnh tổng suất đặt nếu cần.")) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/seat-status.json`,{type:"POST",data:{seat:this.currentSeat.number,seat_action:"unreserve"}}));
  }
  get showManage() { return this.data.can_manage && !this.tv; }
  get canChangeCount() { return this.showManage && (this.isOpen || this.isRunning); }
  get showBiggest() { return this.data.show_biggest; }
  get showSmallest() { return this.data.show_smallest; }
  get showMost() { return this.data.show_most; }
  get canConfirmAwards() { return this.showManage && (this.isSettling || this.isFinished); }
  get hasManualAwards() { return (this.data.awards || []).some((a) => a.manual); }
  get awards() {
    return (this.data.awards || []).map((a) => ({
      ...a, draftKey: "manual-award-"+a.key,
      isCount: a.kind === "most",
      isWeight: !a.manual && a.kind !== "most",
      isTotal: a.kind === "total", targetLabel: a.target_grams ? formatKg(a.target_grams) : "",
      result: a.result ? { ...a.result, weight_label: a.result.weight_grams == null ? "Chưa cân" : formatKg(a.result.weight_grams), clock: formatTime(a.result.caught_at || a.result.weighed_at),
        confirmed_label: a.result.confirmed_at ? new Date(a.result.confirmed_at).toLocaleString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh" }) : "" } : null,
      activeError: this.activeAwardKey === a.key ? this.error : "",
      editing: this.activeAwardKey === a.key,
    }));
  }
  get countRanking() {
    const rows = this.data.count_ranking || [];
    return this.tv ? rows.slice(0, 10) : rows;
  }
  @action openManualAward(key) {
    this.activeAwardKey = this.activeAwardKey === key ? null : key;
    this.error = "";
  }
  @action confirmManualAward(key, event) {
    event.preventDefault();
    const draftElement=event.currentTarget;
    if (!this.canConfirmAwards || !window.confirm("Xác nhận công bố ô nhận hạng mục này?")) { return; }
    const payload = Object.fromEntries(new FormData(event.currentTarget));
    payload.award_key = key;
    this.perform(async () => {
      await ajax(`/giai-dau/${this.data.id}/manual-award.json`, { type: "POST", data: payload });
      clearDraft(draftElement); this.activeAwardKey = null;
    });
  }
  @action removeManualAward(key) {
    if (!this.canConfirmAwards || !window.confirm("Gỡ kết quả của hạng mục này?")) { return; }
    this.activeAwardKey = key;
    this.perform(async () => {
      await ajax(`/giai-dau/${this.data.id}/manual-award.json`, { type: "POST", data: { award_key: key, remove: "true" } });
      this.activeAwardKey = null;
    });
  }
  get ranking() {
    const rows = (this.data.ranking || []).map((r) => this.decorate(r));
    return this.tv ? rows.slice(0, 10) : rows;
  }
  get history() {
    const rows = (this.data.history || []).map((r) => ({
      ...this.decorate(r),
      can_void: this.showManage && (this.isRunning || this.isSettling || this.isFinished) && !r.voided,
    }));
    return this.tv ? rows.slice(0, 6) : rows;
  }
  get seats() {
    const medals = { 1: "🥇 1", 2: "🥈 2", 3: "🥉 3" };
    return (this.data.seats || []).map((s) => ({
      ...this.sessionInfo(s),
      ...s,
      weight_label: s.weight_grams != null ? formatKg(s.weight_grams) : "",
      min_label: s.min_weight_grams != null ? formatKg(s.min_weight_grams) : "",
      seat_max_label: s.seat_max_weight_grams != null ? formatKg(s.seat_max_weight_grams) : "",
      seat_min_label: s.seat_min_weight_grams != null ? formatKg(s.seat_min_weight_grams) : "",
      delivered_gifts: this.showManage ? (this.data.gifts||[]).reduce((n,g)=>n+(g.grants||[]).filter(r=>r.seat===s.number&&r.delivered).length,0) : 0,
      rank_badge: medals[s.top_rank] || "",
      latest: s.number === this.data.latest_seat,
      has_gift: (this.data.spontaneous_gifts || []).some(g=>g.seat===s.number&&!g.cancelled) || (this.data.gifts||[]).some(g=>(g.grants||[]).some(r=>r.seat===s.number)),
      selected: s.number === this.activeSeat,
      selected_for_weigh: s.number === this.draftSeat,
      option_label: `Ô ${s.number}${s.angler_label ? " · " + s.angler_label : ""}`,
      photo_label: `Xem ảnh đối chứng ô ${s.number}`,
      aria_label: `Ô ${s.number}${this.display.booked ? ", "+(s.occupied ? "có người ngồi" : s.reserved ? "đã đặt trước" : "trống") : ""}${this.display.fish_count ? ", "+s.count+" con" : ""}${s.top_rank ? ", hạng " + s.top_rank : ""}${s.min_weight_grams != null ? ", cá nhỏ nhất" : ""}`,
    }));
  }

  sessionInfo(s) {
    if (!this.display.sessions || !s.occupied) { return {}; }
    if (!s.session_ends_iso) { return { session_state: "missing", session_label: "Chưa có giờ hết ca" }; }
    const end = Date.parse(s.session_ends_iso);
    if (s.session_starts_iso && Date.parse(s.session_starts_iso) > this.now + this.offset) { return { session_state: "upcoming", session_label: "Chờ vào ca", session_clock: formatTime(s.session_ends_iso) }; }
    const left = end - (this.now + this.offset);
    const minutes = Math.ceil(left / 60000);
    const warning = this.data.seat_warning_minutes || 30;
    const state = left <= 0 ? "expired" : minutes <= Math.min(10, warning) ? "urgent" : minutes <= warning ? "soon" : "normal";
    const label = left <= 0 ? "Hết ca " + Math.floor(-left / 60000) + " phút" : minutes >= 60 ? "Còn " + Math.floor(minutes / 60) + "h " + (minutes % 60) + "p" : "Còn " + minutes + " phút";
    return { session_state: state, session_label: label, remaining_ms: left, session_clock: formatTime(s.session_ends_iso), expired: left <= 0 };
  }
  get alertSeats() { return this.seats.filter((s) => ["expired", "urgent", "soon", "missing"].includes(s.session_state)).sort((a, b) => (a.remaining_ms ?? Infinity) - (b.remaining_ms ?? Infinity)); }
  get sessionEditing() { return this.sessionMode === "edit_session"; }
  get sessionExtending() { return this.sessionMode === "extend_session"; }
  get sessionNew() { return this.sessionMode === "new_session"; }
  get sessionFormOpen() { return Boolean(this.sessionMode); }
  get sessionModeLabel() { return this.sessionExtending ? "Lưu nối ca" : this.sessionNew ? "Nhận ca mới" : "Lưu giờ ca"; }
  get sessionStartVisible() { return !this.sessionExtending; }
  localDate(ms) { return new Date(ms + 7 * 3600000).toISOString().slice(0, 16); }
  defaultSession(startMs = this.now + this.offset) {
    this.sessionStart = this.localDate(startMs);
    this.sessionEnd = this.localDate(startMs + 5 * 3600000);
  }
  @action setSessionStart(e) { this.sessionStart = e.target.value; }
  @action setSessionEnd(e) { this.sessionEnd = e.target.value; }
  @action quickHours(hours) {
    const base = this.sessionExtending ? this.currentSeat?.session_ends_at : this.sessionStart;
    const ms = Date.parse(base + "+07:00");
    if (Number.isFinite(ms)) { this.sessionEnd = this.localDate(ms + hours * 3600000); }
  }
  @action openSession(mode) {
    if (!this.currentSeat?.occupied) { return; }
    this.sessionMode = this.sessionMode === mode ? "" : mode;
    if (!this.sessionMode) { return; }
    if (mode === "new_session") { this.defaultSession(Math.max(this.now + this.offset, Date.parse(this.currentSeat.session_ends_iso) || 0)); }
    else {
      this.sessionStart = this.currentSeat.session_starts_at || this.localDate(this.now + this.offset);
      this.sessionEnd = this.currentSeat.session_ends_at || this.localDate(this.now + this.offset + 5 * 3600000);
      if (mode === "extend_session") { this.quickHours(5); }
    }
  }
  @action saveSession(event) {
    event.preventDefault();
    const draftElement=event.currentTarget;
    if (!this.currentSeat?.occupied || !this.canManageSeats || !this.sessionMode) { return; }
    const payload = Object.fromEntries(new FormData(event.currentTarget));
    payload.seat = this.currentSeat.number;
    payload.seat_action = this.sessionMode;
    this.perform(async () => {
      await ajax(`/giai-dau/${this.data.id}/seat-status.json`, { type: "POST", data: payload });
      clearDraft(draftElement); if (payload.seat_action === "new_session" && payload.target_seat) { this.activeSeat = Number(payload.target_seat); }
      this.sessionMode = "";
    });
  }
  @action async toggleSessionSound() {
    if (this.alertSound) { this.alertSound = false; return; }
    try {
      const AudioCtor = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtor) { return; }
      this.context ||= new AudioCtor();
      await this.context.resume();
      this.alertSound = true;
      this.alerted.clear();
      this.beep(440);
      this.checkSessionAlerts();
    } catch { this.alertSound = false; }
  }
  checkSessionAlerts() {
    if (!this.alertSound || !this.canManageSeats) { return; }
    let play = false;
    for (const seat of this.alertSeats) {
      if (seat.session_state === "missing") { continue; }
      const key = seat.number + ":" + seat.session_ends_iso + ":" + seat.session_state;
      if (!this.alerted.has(key)) { this.alerted.add(key); play = true; }
    }
    if (play) { this.beep(440); }
  }
  @action focusAlert(n) {
    this.activeSeat = n;
    this.sessionMode = "";
    this.showReservation = false;
    this.receiveOpen=false;this.moveOpen=false;this.seatHistoryOpen=false;
    this.refresh(true);
  }
  @action async refreshMedia() { await new Promise(resolve=>requestAnimationFrame(resolve));return this.refresh(true); }

  get currentSeat() { return this.seats.find((s) => s.number === this.activeSeat); }
  get occupiedSeats() { return this.seats.filter((s) => s.occupied); }
  get vacantSeats() { return this.seats.filter((s) => !s.occupied && !s.reserved); }
  get nonOccupiedSeats() { return this.seats.filter((s) => !s.occupied); }
  get canManageSeats() { return this.showManage && (this.isOpen || this.isRunning); }
  get canReport() { return this.showManage && (this.isRunning || this.isSettling); }
  get weighLocked() { return this.busy || this.uploadFailed; }
  get seatHistory() { return this.history.filter(r=>r.seat===this.activeSeat); }
  get submittingPhoto() { return this.busy || this.photoBusy; }
  get noMoveTargets() { return this.vacantSeats.length === 0; }
  get missingDraftSeat() { return this.draftSeat == null; }
  get seatEvents() {
    const names = { check_in: "Nhận ô", move: "Đổi ô", move_reservation: "Đổi ô đặt trước", check_out: "Trả ô", edit_session: "Sửa giờ ca", extend_session: "Nối ca", new_session: "Nhận ca mới", reserve: "Đặt trước", unreserve: "Hủy đặt trước" };
    return (this.data.seat_events || []).map((e) => ({ ...e, label: names[e.action], selected:e.seat===this.activeSeat || e.target_seat===this.activeSeat }));
  }
  get totalWeight() { return this.data.total_grams == null ? "Chưa cân" : formatKg(this.data.total_grams); }
  get fee() { return this.data.fee_text || (this.data.fee_vnd ? this.data.fee_vnd.toLocaleString("vi-VN") + " đ/người" : "Chưa thu phí"); }
  get endClock() { return formatTime(this.data.ends_at_iso); }
  get startClock() { return formatTime(this.data.starts_at_iso); }
  get timer() {
    if (this.isFinished) { return this.data.competition ? "Đã trao giải" : "Đã hoàn tất"; }
    if (this.isSettling) { return "Đang tổng kết"; }
    if (this.data.status === "cancelled") { return "Đã hủy"; }
    const start = Date.parse(this.data.starts_at_iso);
    const now = this.now + this.offset;
    const deadline = this.isOpen && start > now ? start : Date.parse(this.data.ends_at_iso);
    if(!Number.isFinite(deadline)) return "—";
    const remaining = Math.max(0,Math.floor((deadline-now)/1000));
    if(!remaining) return "Hết giờ dự kiến";
    const days=Math.floor(remaining/86400);
    const hh=String(Math.floor(remaining%86400/3600)).padStart(2,"0");
    const mm=String(Math.floor(remaining%3600/60)).padStart(2,"0");
    const ss=String(remaining%60).padStart(2,"0");
    return (days ? days+" ngày " : "")+`${hh}:${mm}:${ss}`;
  }
  get timerLabel() { return this.isFinished?"Kết quả chính thức":this.isOpen&&Date.parse(this.data.starts_at_iso)>this.now+this.offset?"Bắt đầu sau":"Thời gian còn lại"; }
  get rankingTitle() { return this.data.ranking_smallest ? "Xếp hạng cá nhỏ theo ô" : "Xếp hạng cá lớn theo ô"; }
  get selectedSeatLabel() { return this.activeSeat ? `Nhật ký ô ${this.activeSeat}` : "Nhật ký cân cá mới nhất"; }
  get eligibleText() {
    const fish = this.data.qualifying_species || "Mọi loại cá";
    const weight = this.data.min_weight_kg;
    return fish + (Number(weight) > 0 ? ` · tối thiểu ${Number(weight).toLocaleString("vi-VN")} kg` : "");
  }
  decorate(r) {
    const latest = !r.voided && r.id === this.data.latest_id;
    const age = this.now + this.offset - Date.parse(r.weighed_at);
    return { ...r, weight_label: r.weight_grams == null ? "1 con · Chưa cân" : formatKg(r.weight_grams), has_weight:r.weight_grams!=null, clock: formatTime(r.weighed_at), caught_clock:formatTime(r.caught_at || r.weighed_at), latest, latestLabel: age >= 0 && age < 300000 ? "Vừa báo" : "Mới nhất" };
  }

  async refresh(force = false) {
    if (this.isDestroying || this.isDestroyed || (this.busy && !force) || !this.canApplyRefresh(force)) { return; }
    const seq = ++this.sequence;
    try {
      const result = await ajax(`/giai-dau/${this.data.id}.json`, { data: { ...(this.activeSeat ? {seat:this.activeSeat}:{}), access:new URLSearchParams(window.location.search).get("access"), tv:(this.tv||this.preview)?"true":"false" } });
      if (seq !== this.sequence || this.isDestroying || this.isDestroyed || !this.canApplyRefresh(force) || (this.busy && !force)) { return; }
      const previous = this.lastId;
      this.lastId = result.latest_id || 0;
      if(this.data.can_manage&&!result.can_manage||result.visibility_mode!==this.data.visibility_mode||JSON.stringify(result.display)!==JSON.stringify(this.display)){
        this.queue=[];this.notice="";this.flash=[];
      }else{this.notifyChanges(this.data,result);}
      this.data = result;
      this.draftCount = result.manual_count;
      this.offset = Date.parse(result.server_now) - Date.now();
      this.sync_error = false;
      if (this.sound && this.lastId > previous) { this.beep(); }
    } catch (error) {
      if (seq !== this.sequence || this.isDestroying || this.isDestroyed) { return; }
      const status = error?.jqXHR?.status || error?.status;
      if (status === 404) {
        // Deleted events must not continue to display stale rankings on TVs.
        window.location.assign("/giai-dau");
        return;
      }
      if (status === 422 && this.activeSeat && this.canApplyRefresh(force)) {
        this.activeSeat = null;
        return this.refresh(true);
      }
      this.sync_error = true;
    }
  }

  async perform(task) {
    if (this.busy) { return; }
    this.busy = true;
    this.error = "";
    try {
      await task();
      await new Promise(resolve=>requestAnimationFrame(resolve));
      await this.refresh(true);
    } catch (error) {
      const details = error?.jqXHR?.responseJSON || error?.responseJSON;
      this.error = details?.errors?.join(". ") || error?.message || "Không thực hiện được thao tác.";
    } finally { this.busy = false; }
  }

  @action setCount(event) {
    this.draftCount = event.target.value;
  }

  @action saveCount(event) {
    event.preventDefault();
    const form=event.currentTarget;
    this.perform(async()=>{await ajax(`/giai-dau/${this.data.id}/live-count.json`, { type: "POST", data: { manual_count: this.draftCount } });clearDraft(form);});
  }

  @action transition(target) {
    const messages = {
      running: "Bắt đầu thi đấu? Không cần duyệt danh sách hay bốc thăm.",
      settling: "Kết thúc giờ thi đấu và chuyển sang tổng kết? Vẫn cân được cá đã lên đúng giờ.",
      finished: "Trao giải và công bố kết quả chính thức? Hãy kiểm tra các lượt cân và giải thủ công.",
      reopened: "Mở lại giai đoạn tổng kết? Có thể cân bổ sung cá lên đúng giờ. Giải thủ công cần xác nhận lại.",
      cancelled: "Bạn muốn hủy giải này?",
    };
    if (target === "settling" && this.now + this.offset < Date.parse(this.data.ends_at_iso)) {
      if (!window.confirm("Chưa đến giờ kết thúc dự kiến. Dừng thi đấu sớm ngay bây giờ? Cá lên sau thời điểm dừng không được tính.")) { return; }
    } else if (!window.confirm(messages[target])) { return; }
    const reason = target === "reopened" ? window.prompt("Lý do mở lại giải (3–200 ký tự):") : null;
    if (target === "reopened" && (reason === null || reason.trim().length < 3)) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/transition.json`, { type: "POST", data: { target, reason, early_confirm: target === "settling" ? "true" : "false" } }));
  }

  @action openWeigh(n) {
    if (!this.canReport || this.busy) { return; }
    const requested = Number(n);
    const found = this.seats.find((s) => s.number === requested);
    this.draftSeat = found?.number || this.occupiedSeats[0]?.number || null;
    this.clearPhoto();
    this.error = "";
    this.weighOptions = this.seats.map(s=>({number:s.number, label:s.option_label,initial:s.number===this.draftSeat}));
    this.weighKey=globalThis.crypto?.randomUUID?.() || (Date.now().toString(36)+"-"+Math.random().toString(36).slice(2)+"-"+Math.random().toString(36).slice(2));
    this.uploadProgress=null;this.uploadFailed=false;this.pendingWeighPayload=null;
    this.showWeigh = true;
    requestAnimationFrame(() => document.getElementById("sorae-weigh-seat")?.focus());
  }

  @action closeWeigh() {
    if (this.busy) { return; }
    if(!this.uploadFailed && document.querySelector(".sl-weight-form[data-sorae-dirty=true]")&&!window.confirm("Đóng biểu mẫu? Nội dung văn bản vẫn được lưu dưới dạng bản nháp; ảnh cần chọn lại."))return;
    if (this.uploadFailed && !window.confirm("Chưa xác nhận lưu. Hãy kiểm tra nhật ký trước khi báo lại để tránh ghi trùng. Đóng?")) return;
    this.showWeigh = false;
    this.uploadProgress=null;this.uploadFailed=false;this.pendingWeighPayload=null;
    this.error = "";
    this.clearPhoto();
    requestAnimationFrame(() => document.getElementById("sorae-report-fab")?.focus());
  }

  @action modalKeydown(event) {
    if (event.key === "Escape") {
      event.preventDefault();
      this.closeWeigh();
    } else if (event.key === "Tab") {
      const controls = Array.from(event.currentTarget.querySelectorAll("button:not(:disabled), input:not(:disabled), select:not(:disabled), a[href]"));
      if (!controls.length) { event.preventDefault(); return; }
      const first = controls[0];
      const last = controls[controls.length - 1];
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
      }
    }
  }

  @action restoreWeighDraft(event){const key=event.detail.request_key;if(typeof key==="string" && /^[a-zA-Z0-9-]{16,64}$/.test(key)){this.weighKey=key;this.error="Đã khôi phục nội dung nháp. Kiểm tra nhật ký nếu lần gửi trước chưa rõ kết quả; chọn lại ảnh nếu cần.";}}
  @action setWeighSeat(event) {
    const value = Number(event.target.value);
    this.draftSeat = value > 0 ? value : null;
  }

  @action clearPhoto() {
    this.photoSequence++;
    this.photoData = "";
    this.photoInfo = "";
    this.selectedFile = "";
    this.photoError = "";
    this.photoBusy = false;
    // Clear native file selections so the same image can be chosen again.
    for (const id of ["sorae-camera-photo", "sorae-library-photo"]) {
      const input = document.getElementById(id);
      if (input) { input.value = ""; }
    }
  }

  @action async photoChange(event) {
    const file = event.target.files?.[0];
    if (!file) { return; }
    this.clearPhoto();
    const seq = ++this.photoSequence;
    this.selectedFile = file.name;
    this.photoBusy = true;
    try {
      const result = await compressPhoto(file);
      if (seq !== this.photoSequence || this.isDestroying || this.isDestroyed) { return; }
      this.photoData = result.data;
      this.photoInfo = `${Math.ceil(file.size / 1024)} KB → ${Math.ceil(result.bytes / 1024)} KB · ${result.width} × ${result.height}`;
    } catch (error) {
      if (seq === this.photoSequence) { this.photoError = error.message || "Không xử lý được ảnh."; }
    } finally {
      if (seq === this.photoSequence) { this.photoBusy = false; }
    }
  }

  @action adjustFishQuantity(delta,event){
    const input=event.currentTarget.closest("form")?.elements.namedItem("fish_quantity");
    if(!input)return;
    input.value=String(Math.max(1,Math.min(50,(Number(input.value)||1)+delta)));
    input.dispatchEvent(new Event("input",{bubbles:true}));
  }

  @action saveWeighing(event) {
    event.preventDefault();
    const draftElement=event.currentTarget;
    if (this.photoBusy || this.busy) { return; }
    if (this.photoError) { this.error = "Hãy chọn lại hoặc xóa ảnh lỗi."; return; }
    if (this.data.photo_required && !this.photoData) { this.error = "Giải này yêu cầu ảnh xác nhận."; return; }
    if (!this.draftSeat) { this.error = "Hãy chọn ô câu."; return; }
    const fd = new FormData(event.currentTarget);
    fd.delete("camera_photo");
    fd.delete("library_photo");
    const payload = this.pendingWeighPayload || {...Object.fromEntries(fd),seat:this.draftSeat,photo_data:this.photoData,request_key:this.weighKey};
    this.pendingWeighPayload=payload;
    this.uploadFailed=false;
    this.perform(async () => {
      try {
        await uploadWeighing(`/giai-dau/${this.data.id}/weighings.json`,payload,p=>{this.uploadProgress={...this.uploadProgress,...p};});
      } catch(e) { this.uploadFailed=!e.definitive; if(e.definitive){this.pendingWeighPayload=null;this.uploadProgress=null;} throw e; }
      clearDraft(draftElement); this.showWeigh = false;
      this.clearPhoto();
      if(this.activeSeat) this.activeSeat = Number(payload.seat);
      requestAnimationFrame(() => document.getElementById("sorae-report-fab")?.focus());
    });
  }

  @action checkIn(event) {
    event.preventDefault();
    const draftElement=event.currentTarget;
    if (!this.currentSeat || this.currentSeat.occupied || !this.canManageSeats) { return; }
    const payload = Object.fromEntries(new FormData(event.currentTarget));
    payload.seat = this.currentSeat.number;
    payload.seat_action = "check_in";
    this.perform(async()=>{await ajax(`/giai-dau/${this.data.id}/seat-status.json`, { type: "POST", data: payload });clearDraft(draftElement); this.receiveOpen=false;});
  }

  @action checkOut(n) {
    if (!this.canManageSeats || !window.confirm(`Trả ô ${n}? Kết quả cân trước đó vẫn được giữ.`)) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/seat-status.json`, { type: "POST", data: { seat: n, seat_action: "check_out" } }));
  }

  @action openCorrection(row) {
    this.correction = { ...row, weight_kg: row.weight_grams == null ? "" : row.weight_grams / 1000 };
    this.error = "";
  }
  @action closeCorrection() { this.correction = null; }
  @action saveCorrection(event) {
    event.preventDefault();
    const draftElement=event.currentTarget;
    if (!this.correction || !this.showManage) { return; }
    const id = this.correction.id;
    const data = Object.fromEntries(new FormData(event.currentTarget));
    this.perform(async () => {
      await ajax(`/giai-dau/${this.data.id}/weighings/${id}.json`, { type: "PUT", data });
      clearDraft(draftElement); this.correction = null;
    });
  }

  @action voidWeighing(id) {
    const reason = window.prompt("Lý do hủy lượt cân (lượt cân bị hủy không còn tính giải):");
    if (reason === null) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/weighings/${id}/void.json`, { type: "POST", data: { reason } }));
  }

  @action chooseSeat(n) {
    if(this.tv || this.busy) return;
    this.activeSeat = n;
    this.sessionMode = "";
    this.showReservation = false;
    this.receiveOpen=false;this.moveOpen=false;this.seatHistoryOpen=false;
    this.defaultSession();
    this.refresh(true);
    requestAnimationFrame(()=>document.querySelector("#sorae-seat-detail button")?.focus());
  }

  @action clearSeat() {
    if(this.busy || this.showWeigh) return;
    if(document.querySelector("#sorae-seat-detail form[data-sorae-dirty=true]") && !window.confirm("Đóng bảng ô? Nội dung nhập được giữ dưới dạng bản nháp trên thiết bị."))return;
    this.activeSeat = null;
    this.sessionMode = "";
    this.showReservation = false;
    this.refresh();
  }

  @action seatKeydown(e) { if(e.key==="Escape") {e.preventDefault();this.clearSeat();} else if(e.key==="Tab"){const controls=[...e.currentTarget.querySelectorAll("button:not(:disabled),input:not(:disabled),select:not(:disabled),a[href],summary")].filter(el=>el.getClientRects().length);const first=controls[0],last=controls.at(-1);if(e.shiftKey&&document.activeElement===first){e.preventDefault();last?.focus();}else if(!e.shiftKey&&document.activeElement===last){e.preventDefault();first?.focus();}} }
  @action refreshNow() { this.refresh(); }

  @action fullscreen() {
    const el = document.getElementById("sorae-live-tv");
    if (el?.requestFullscreen) { el.requestFullscreen().catch(() => {}); }
  }

  beep(frequency = 660) {
    const ctx = this.context;
    if (!ctx || ctx.state !== "running") { return; }
    const tone = ctx.createOscillator();
    const gain = ctx.createGain();
    tone.type = "sine";
    tone.frequency.value = frequency;
    gain.gain.setValueAtTime(0.1, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.35);
    tone.connect(gain).connect(ctx.destination);
    tone.start();
    tone.stop(ctx.currentTime + 0.36);
  }

  @action async toggleSound() {
    if (this.sound) { this.sound = false; return; }
    try {
      const AudioCtor = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtor) { return; }
      this.context ||= new AudioCtor();
      await this.context.resume();
      this.sound = true;
      this.beep();
    } catch { this.sound = false; }
  }

  <template>
    <section class={{if this.tv "sorae-live sorae-live-tv" "sorae-live"}} data-tv-theme={{this.tvTheme}} id={{if this.tv "sorae-live-tv" "sorae-live-detail"}}>
      {{#if this.notice}}<div class="st-notice" role="status">{{this.notice}}</div>{{/if}}
      {{#if this.tv}}
        <div class="sl-tv-stage" data-idle={{if this.hiddenTools "yes" "no"}} {{on "pointermove" this.showTools}} {{on "pointerdown" this.showTools}} {{on "keydown" this.showTools}}>
          <header class="sl-tv-header">
            <div class="sl-tv-brand">
              {{#if this.data.pond_logo.url}}<img src={{this.data.pond_logo.url}} alt="Logo hồ" />{{/if}}
              {{#if this.data.event_logo.url}}<img src={{this.data.event_logo.url}} alt="Logo giải" />{{/if}}
              <div><div class="sl-live-status" data-status={{this.data.status}}>{{this.data.status_label}}</div><h1>{{this.data.title}}</h1><p>{{this.data.pond_name}} {{this.data.address}}</p></div>
            </div>
            {{#if this.display.schedule}}<div class="sl-tv-clock"><span>{{this.timerLabel}}</span><strong data-density={{this.tvClockDensity}}>{{this.timer}}</strong><small>{{this.startClock}} – {{this.endClock}}</small></div>{{/if}}
            <div class="sl-tv-tools">
              <details class="st-settings"><summary>Trình chiếu</summary>
              <div><label>Chế độ<select {{on "change" this.changeScreen}}><option value="auto">Tự động</option><option value="fixed" selected={{this.fixedTV}}>Cố định</option><option value="rotate" selected={{this.rotatingTV}}>Luân phiên</option></select></label>
              <label>Thời gian<select {{on "change" this.intervalChange}}>{{#each this.intervals as |interval|}}<option value={{interval.n}} selected={{interval.active}}>{{interval.n}} giây</option>{{/each}}</select></label>
              <label>Ghim trang<select {{on "change" this.changeSlide}}><option disabled selected>Chọn trang</option>{{#each this.playlist as |p|}}<option value={{p.key}}>{{p.label}}</option>{{/each}}</select></label>
              {{#each this.tvDeck key="key" as |p|}}{{#unless p.main}}<label><input type="checkbox" checked={{p.enabled}} {{on "change" (fn this.changeModule p.key)}} /> {{p.label}}</label>{{/unless}}{{/each}}</div></details>
              <a class="sl-btn sl-icon-btn" href={{this.tvExit}} title="Thoát TV" aria-label="Thoát TV">↩</a>
              <button class="sl-btn sl-icon-btn" type="button" title="Toàn màn hình" aria-label="Toàn màn hình" {{on "click" this.fullscreen}}>⛶</button>
              <button class="sl-btn sl-icon-btn" type="button" title="Chuông báo cá" aria-label="Chuông báo cá" aria-pressed={{this.sound}} {{on "click" this.toggleSound}}>{{if this.sound "🔔" "🔕"}}</button>
              <select aria-label="Nền TV" {{on "change" this.changeTVTheme}}><option value="auto">Theo Sorae</option><option value="light">Sáng</option><option value="dark">Tối</option></select>
              {{#if this.canShare}}<TournamentQR @path={{this.sharePath}} @live={{true}} @compact={{true}} />{{/if}}
            </div>
          </header>
          <div class="sl-tv-stats">
            {{#if this.display.booked}}<div><span>{{this.mainSeatLabel}}</span><strong>{{this.mainSeatCount}}{{#if this.display.capacity}} / {{this.data.capacity}}{{/if}}</strong></div>{{else if this.display.capacity}}<div><span>Tổng ô</span><strong>{{this.data.capacity}}</strong></div>{{/if}}
            {{#if this.display.fish_count}}<div><span>Số cá</span><strong>{{this.data.fish_count}}</strong></div><div><span>Ô lên cá</span><strong>{{this.data.caught_seat_count}}</strong></div>{{/if}}
            {{#if this.showTotalWeight}}<div><span>Tổng cân</span><strong>{{this.totalWeight}}</strong></div>{{/if}}
          </div>
          {{#if this.currentPage.main}}
          {{#if this.showAwards}}<div class="sl-tv-awards" data-density={{this.tvAwardDensity}}>
            {{#each this.tvAwards key="key" as |a|}}
              <article data-kind={{a.kind}} data-result={{if a.result "yes" "no"}}>
                <h2 title={{a.title}}>{{a.title}}</h2>
                {{#if a.result}}
                  <div class="sl-tv-award-score">
                    <strong class="sl-tv-award-seat">Ô {{a.result.seat}}</strong>
                    {{#if a.isCount}}<strong class="sl-tv-award-value">{{a.result.fish_count}} con</strong>{{else if a.isWeight}}<strong class="sl-tv-award-value">{{a.result.weight_label}}</strong>{{/if}}
                  </div>
                  {{#if this.display.schedule}}{{#if a.weighClock}}<small>Giờ ghi nhận: {{a.weighClock}}</small>{{/if}}{{/if}}
                {{else}}<strong class="sl-tv-no-result">{{if a.manual "Chờ xác nhận" "Chưa có kết quả"}}</strong>{{/if}}
                {{#if a.prize}}<p title={{a.prize}}>{{a.prize}}</p>{{/if}}
              </article>
            {{/each}}
            {{#if this.tvMoreAwards}}<small class="sl-tv-more">+{{this.tvMoreAwards}} hạng mục khác trên trang giải</small>{{/if}}
          </div>{{/if}}
          <div class="sl-tv-body" data-results={{if this.tvHasResults "yes" "no"}} data-gifts={{if this.tvHasGift "yes" "no"}}>
            {{#if this.tvHasResults}}<div class="sl-tv-side">
              {{#if this.showRanking}}<section class="sl-tv-ranking" data-density={{this.tvRankDensity}}>
                <h2>{{this.tvRankingHeading}}</h2>
                <div class="sl-tv-rank-list">
                  {{#if this.showWeightRanking}}{{#each this.tvRanking as |r|}}
                    <div class="sl-tv-rank-row" data-rank={{r.rank}}><span class="sl-tv-rank-number">#{{r.rank}}</span><strong class="sl-tv-row-seat">Ô {{r.seat}}</strong><strong class="sl-tv-row-value">{{r.weight_label}}</strong><small>{{r.clock}}</small></div>
                  {{else}}<p class="sl-tv-empty">Chưa có lượt cân hợp lệ.</p>{{/each}}{{/if}}
                  {{#if this.showMost}}{{#each this.tvCountRanking as |r|}}<div class="sl-tv-rank-row sl-tv-count-rank" data-rank={{r.rank}}><span class="sl-tv-rank-number">#{{r.rank}}</span><strong class="sl-tv-row-seat">Ô {{r.seat}}</strong><strong class="sl-tv-row-value">{{r.fish_count}} con</strong><small>Số cá</small></div>{{else}}<p class="sl-tv-empty">Chưa có cá đủ điều kiện.</p>{{/each}}{{/if}}
                </div>
              </section>{{/if}}
              {{#if this.showHistory}}<section class="sl-tv-recent" data-density={{this.tvRecentDensity}}>
                <h2>Cá vừa lên</h2>
                <div class="sl-tv-recent-list">
                  {{#each this.tvRecent key="id" as |r|}}
                    <div class="sl-tv-recent-row" data-latest={{if r.latest "yes" "no"}}>
                      {{#if r.photo_url}}<img src={{r.photo_url}} alt="Ảnh cân" />{{/if}}
                      <div class="sl-tv-recent-info"><div><strong class="sl-tv-row-seat">Ô {{r.seat}}</strong><strong class="sl-tv-row-value">{{r.weight_label}}</strong></div><small>{{r.clock}} · {{if r.species r.species "Chưa ghi loại cá"}}</small></div>
                    </div>
                  {{else}}<p class="sl-tv-empty">Chưa có lượt cân.</p>{{/each}}
                </div>
              </section>{{/if}}
            </div>{{/if}}
              {{#if this.tvHasGift}}<section class="sl-tv-gifts"><h2>Rung &amp; quà</h2>{{#each this.tvGifts key="id" as |g|}}<div><span>{{g.title}} · {{g.reward}} · {{g.status}}</span>{{#if this.display.gift_stock}}<strong>{{if g.limited g.remaining "Không giới hạn"}}{{#if g.limited}} / {{g.stock}}{{/if}}</strong>{{/if}}</div>{{/each}}{{#each this.tvSpontaneous key="id" as |g|}}<div><span>Ô {{g.seat}} · {{g.title}}</span>{{#if g.value}}<strong>{{g.value}}</strong>{{/if}}</div>{{/each}}{{#if this.tvMoreGifts}}<small>+{{this.tvMoreGifts}} chương trình khác</small>{{/if}}</section>{{/if}}
          </div>
          {{else}}
          <section class="st-slide">
            <h2>{{this.currentPage.label}}</h2>
            <div class={{if this.currentPage.grid "st-cells" "st-scores"}}>
              {{#each this.currentPage.items as |entry|}}
              <div><span>{{entry.title}}</span><b>{{entry.info}}</b><strong>{{entry.score}}</strong><small>{{entry.sub}}</small></div>
              {{/each}}
            </div>
          </section>
          {{/if}}
          <footer class="sl-tv-footer"><span>SORAE TRỰC TIẾP · {{if this.isFinished "Kết quả chính thức" "Kết quả tạm thời"}}</span><span>{{if this.sync_error "Mất kết nối · Đang thử lại" "Tự đồng bộ khoảng 10 giây"}}</span></footer>
        </div>
      {{else}}
      {{#if this.canSwitch}}<div class="st-pair"><strong>{{if this.preview "Góc nhìn cần thủ" "Điều hành chủ hồ"}}</strong><button class="sl-btn" disabled={{this.viewLocked}} type="button" {{on "click" this.switchView}}>{{if this.preview "Về điều hành" "Xem như cần thủ"}}</button></div>{{/if}}
      <div class="sl-scoreboard-hero">
      <header class="sl-header">
        <div class="sorae-brand-row">
          {{#if this.data.pond_logo.url}}<img src={{this.data.pond_logo.url}} alt="Logo hồ câu" />{{/if}}
          {{#if this.data.event_logo.url}}<img src={{this.data.event_logo.url}} alt="Logo giải câu" />{{/if}}
          <div>
          <div class="sl-live-status" data-status={{this.data.status}}><span class="sl-status-dot" aria-hidden="true"></span>{{this.data.status_label}}</div>
          <h1>{{this.data.title}}</h1>
          <p>{{#if this.data.pond_path}}<a href={{this.data.pond_path}}>{{this.data.pond_name}}</a>{{else}}{{this.data.pond_name}}{{/if}} · {{this.data.address}}</p>
          {{#if this.data.owner_info}}<a class="sorae-owner" href={{this.data.owner_info.path}}>{{#if this.data.owner_info.avatar_url}}<img src={{this.data.owner_info.avatar_url}} alt="" loading="lazy"/>{{/if}}@{{this.data.owner_info.username}}</a>{{/if}}
          </div>
        </div>
        <div class="sl-header-actions">
          <a class="sl-btn sl-icon-btn" href={{this.tvLink}} target="_blank" rel="noopener noreferrer" aria-label="Trình chiếu TV" title="Trình chiếu TV">🖥</a>
          {{#if this.canShare}}<ShareTournament @id={{this.data.id}} @path={{this.sharePath}} @title={{this.data.title}} @live={{true}} @compact={{true}} />{{/if}}
          <button class="sl-btn sl-icon-btn sl-sound-btn" type="button" aria-label="Chuông báo cá" title="Chuông báo cá" aria-pressed={{this.sound}} {{on "click" this.toggleSound}}>{{if this.sound "🔔" "🔕"}}</button>
        </div>
      </header>
      {{#if this.display.schedule}}<div class="sl-time">
        <div><span>Bắt đầu {{if this.data.competition "thi đấu" "chương trình"}}</span><strong>{{this.data.starts_label}}</strong></div>
        <div class="sl-countdown"><span>{{this.timerLabel}}</span><strong>{{this.timer}}</strong></div>
        <div><span>{{if this.isFinished "Công bố kết quả" (if this.isSettling "Dừng thi đấu" "Kết thúc dự kiến")}}</span><strong>{{if this.isFinished this.data.finished_at (if this.isSettling this.data.stopped_at this.data.ends_label)}}</strong></div>
      </div>

      {{/if}}
      {{#if this.showManage}}
        <div class="sl-event-controls">
          {{#if this.isOpen}}<button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" (fn this.transition "running")}}>▶ {{if this.data.competition "Bắt đầu giải đấu" "Bắt đầu chương trình"}}</button><span class="sl-muted">Nút Báo cá xuất hiện sau khi bắt đầu.</span>{{/if}}
          {{#if this.isRunning}}<button type="button" class="sl-btn sl-danger-action" disabled={{this.busy}} {{on "click" (fn this.transition "settling")}}>■ Kết thúc {{if this.data.competition "thi đấu" "giờ chương trình"}}</button>{{/if}}
          {{#if this.isSettling}}<button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" (fn this.transition "finished")}}>{{if this.data.competition "🏆 Trao giải & công bố kết quả" "Hoàn tất chương trình"}}</button><span class="sl-muted">Vẫn cân bổ sung cá lên đúng giờ.</span>{{/if}}
          {{#if this.isFinished}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.transition "reopened")}}>↶ Mở lại tổng kết</button>{{/if}}
        </div>
      {{/if}}
      {{#if this.sync_error}}
        <p class="sl-warning" role="status">Mất kết nối cập nhật. Đang thử lại… <button type="button" class="sl-btn" {{on "click" this.refreshNow}}>Tải lại dữ liệu</button></p>
      {{/if}}
      {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}

      <div class="sl-stats sl-primary-stats">
        {{#if this.display.booked}}<div><span>{{this.mainSeatLabel}}</span><strong>{{this.mainSeatCount}}{{#if this.display.capacity}}<small> / {{this.data.capacity}}</small>{{/if}}</strong></div>{{else if this.display.capacity}}<div><span>Tổng ô</span><strong>{{this.data.capacity}}</strong></div>{{/if}}
        {{#if this.display.fish_count}}<div><span>Số cá đã lên</span><strong>{{this.data.fish_count}}</strong>{{#unless this.weightRequired}}{{#unless this.countOnly}}<small>Đã cân: {{this.data.weighed_count}} con</small>{{/unless}}{{/unless}}</div>{{/if}}
        {{#if this.display.fish_count}}<div><span>Ô đã lên cá</span><strong>{{this.data.caught_seat_count}}</strong></div>{{/if}}
        {{#if this.showTotalWeight}}<div><span>Tổng cân</span><strong>{{this.totalWeight}}</strong></div>{{/if}}
      </div>
      <div class="sl-secondary-stats">
        {{#if this.display.booked}}<div><span>Suất đã đặt</span><b>{{this.data.manual_count}}{{#if this.display.capacity}} / {{this.data.capacity}}{{/if}}</b>{{#if this.display.capacity}}<progress aria-label="Số suất đã đặt" max={{this.data.capacity}} value={{this.data.manual_count}}></progress>{{/if}}</div>{{/if}}
        {{#if this.display.available}}<div><span>Chưa đặt</span><b>{{this.data.available_count}}</b></div>{{/if}}
        {{#if this.display.booked}}<div><span>Giữ trước chưa đến</span><b>{{this.data.reserved_count}}</b></div>{{/if}}
        {{#if this.data.competition}}{{#if this.display.fish_count}}<div><span>Cá đạt điều kiện chung</span><b>{{this.data.eligible_count}}</b></div>{{/if}}{{/if}}
      </div>
      </div>

      {{#unless this.tv}}
        <nav class="sl-section-nav" {{sectionNav}} aria-label="Đi tới nội dung chương trình">
          {{#if this.showAwards}}<a href="#sorae-award-section"><span aria-hidden="true">🏆</span>Giải thưởng</a>{{/if}}
          {{#if this.showSeats}}<a href="#sorae-seat-section"><span aria-hidden="true">▦</span>Sơ đồ ô</a>{{/if}}
          {{#if this.showGiftSection}}<a href="#sorae-gift-section"><span aria-hidden="true">🎁</span>Rung &amp; quà</a>{{/if}}
          {{#if this.showRanking}}<a href={{if this.showWeightRanking "#sorae-ranking-section" "#sorae-count-ranking-section"}}><span aria-hidden="true">≡</span>Xếp hạng</a>{{/if}}
          {{#if this.showHistory}}<a href="#sorae-history-section"><span aria-hidden="true">🐟</span>Nhật ký cá</a>{{/if}}
          {{#if this.showGalleryLink}}<a href="#sorae-award-media"><span aria-hidden="true">▧</span>Ảnh</a>{{/if}}
          {{#if this.display.rules}}<a href="#sorae-info-section"><span aria-hidden="true">▤</span>Điều lệ / giá ca</a>{{else if this.display.location}}<a href="#sorae-info-section"><span aria-hidden="true">▤</span>Giá ca</a>{{/if}}
        </nav>
      {{/unless}}

      {{#if this.showAwards}}
      <section class="sl-award-section" id="sorae-award-section" data-tv-section="awards">
        <div class="sl-section-head"><h2>Hạng mục trao giải</h2><span class="sl-muted">{{if this.isFinished "Kết quả chung cuộc" "Kết quả tạm thời"}}</span></div>
        {{#if this.data.one_award_per_seat}}<p class="sl-muted">Mỗi ô chỉ nhận một giải. Ưu tiên: cá to → cá nhỏ → nhiều cá → tổng trọng lượng → lên đầu → lên cuối → gần mục tiêu → thủ công.</p>{{/if}}
        <div class="sl-awards">
          {{#each this.awards key="key" as |award|}}
            <article class="sl-award" data-kind={{award.kind}}>
              <div class="sl-award-head"><span>{{award.title}}</span><span>{{if award.manual "Chủ hồ xác nhận" (if this.isFinished "Chung cuộc" "Đang dẫn đầu")}}</span></div>
              {{#if award.criteria}}<p class="sl-muted">{{award.criteria}}</p>{{/if}}
              {{#if award.species}}<p class="sl-muted">Loại cá: {{award.species}}</p>{{/if}}
              {{#if award.targetLabel}}<p class="sl-muted">Mục tiêu: {{award.targetLabel}}</p>{{/if}}
              {{#if award.result}}
                <div class="sl-award-main">
                  <div><span>Ô câu</span><strong>{{award.result.seat}}</strong></div>
                  <div>
                    {{#if award.isWeight}}
                      <span>{{if award.isTotal "Tổng trọng lượng" "Trọng lượng"}}</span><strong>{{award.result.weight_label}}</strong>{{#if award.isTotal}}<small>{{award.result.fish_count}} con</small>{{else}}<small>{{award.result.clock}} · {{award.result.species}}</small>{{/if}}
                    {{else if award.isCount}}
                      <span>Cá đủ điều kiện</span><strong>{{award.result.fish_count}} con</strong>
                    {{else}}
                      {{#if award.result.recipient}}<span>Cần thủ</span><b>{{award.result.recipient}}</b>{{/if}}
                      {{#if award.result.note}}<small>{{award.result.note}}</small>{{/if}}
                      <small>Đã xác nhận {{award.result.confirmed_label}}</small>
                    {{/if}}
                  </div>
                </div>
              {{else}}
                <p class="sl-no-result">{{if award.manual "Chờ nhà hồ xác nhận" "Chưa có ô đủ điều kiện"}}</p>
              {{/if}}
              <div class="sl-prize">{{if award.prize award.prize "Chưa công bố phần thưởng"}}</div>
              <PrizePhoto @award={{award}} @eventId={{this.data.id}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} />
              {{#if award.manual}}
                {{#if this.canConfirmAwards}}
                  <div class="sl-header-actions">
                    <button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.openManualAward award.key)}}>{{if award.result "Sửa kết quả" "Xác nhận nhận giải"}}</button>
                    {{#if award.result}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.removeManualAward award.key)}}>Gỡ kết quả</button>{{/if}}
                  </div>
                  {{#if award.editing}}
                    {{#if award.activeError}}<p class="sl-warning" role="alert">{{award.activeError}}</p>{{/if}}
                    <form class="sl-manual-award-form" {{draftForm this.draftScope award.draftKey true}} {{on "submit" (fn this.confirmManualAward award.key)}}>
                      <label>Ô nhận giải<input name="seat" type="number" min="1" max={{this.data.capacity}} step="1" required value={{award.result.seat}} /></label>
                      <label>Tên cần thủ công khai (không bắt buộc)<input name="recipient" maxlength="100" value={{award.result.recipient}} /></label>
                      <label>Thành tích / lý do trao giải<textarea name="note" maxlength="500" rows="2">{{award.result.note}}</textarea></label>
                      <button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Lưu và công bố</button>
                    </form>
                  {{/if}}
                {{/if}}
              {{/if}}
            </article>
          {{/each}}
        </div>
        {{#if this.hasManualAwards}}{{#unless this.isFinished}}<p class="sl-muted">Giải thủ công do nhà hồ xác nhận khi tổng kết hoặc sau trao giải.</p>{{/unless}}{{/if}}
      </section>
      {{/if}}
      {{#unless this.data.competition}}
      {{#if this.showGiftSection}}
        <Gifts @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} />
        <section class="sl-panel" data-tv-section="awards"><SpontaneousGifts @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} /></section>
      {{/if}}
      {{/unless}}
      {{#if this.showSeats}}<section class="sl-panel" id="sorae-seat-section" data-tv-section="seats">
        <div class="sl-section-head"><h2>Sơ đồ {{#if this.display.capacity}}{{this.data.capacity}} {{/if}}ô câu</h2><span class="sl-muted">Bấm ô để xem nhật ký</span></div>
        <div class="st-tabs">
          {{#each this.metrics as |m|}}<button type="button" aria-pressed={{m.active}} {{on "click" (fn this.chooseMetric m.key)}}>{{m.title}}</button>{{/each}}
          {{#if this.currentMetric.rows}}<button type="button" {{on "click" this.switchList}}>{{if this.listMode "Lưới ô" "Xếp hạng"}}</button>{{/if}}
        </div>
        {{#unless this.tv}}<div class="sl-seat-filters"><input type="search" placeholder="Tìm số ô hoặc tên" aria-label="Tìm số ô" value={{this.seatSearch}} {{on "input" this.searchSeat}} />
          <select aria-label="Lọc ô câu" {{on "change" this.filterSeat}}>
            <option value="all">Tất cả</option>{{#if this.display.booked}}<option value="empty">Ô trống</option><option value="occupied">Đang câu</option><option value="reserved">Đã đặt</option>{{/if}}{{#if this.showManage}}<option value="expired">Quá giờ</option>{{/if}}{{#if this.display.fish_count}}<option value="fish">Đã lên cá</option>{{/if}}
          </select></div>{{/unless}}
        <div class={{if this.displayRanks "st-ranks" "st-grid"}}>
          {{#each this.gridRows key="number" as |s|}}
            <button type="button" class="st-cell" data-lead={{if s.leader "yes"}} data-new={{if s.recent "yes"}} data-session={{s.session_state}} title={{s.aria_label}} data-muted={{if s.muted "yes"}} aria-label={{s.hint}} aria-pressed={{s.selected}} {{on "click" (fn this.chooseSeat s.number)}}>
              {{#if s.position}}<i>#{{s.position}}</i>{{/if}}
              <span>{{s.code}}{{#if s.reserved}} •{{else if s.occupied}} ●{{/if}}</span><b>{{s.value}}</b>
            </button>
          {{else}}<p>Chưa có kết quả phù hợp.</p>{{/each}}
        </div>
        {{#if this.currentSeat}}
          <div class="sl-seat-overlay"><button type="button" class="sl-seat-shade" aria-label="Đóng bảng ô" {{on "click" this.clearSeat}}></button><div class="sl-seat-detail" id="sorae-seat-detail" role="dialog" aria-modal="true" aria-label="Quản lý ô câu" {{on "keydown" this.seatKeydown}}>
            <div class="sl-section-head">
              <div>
                <h3>Ô {{this.currentSeat.number}}{{#if this.display.booked}} · {{if this.currentSeat.occupied "Có người ngồi" (if this.currentSeat.reserved "Đã đặt trước" "Trống")}}{{/if}}</h3><div class="st-summary">{{#each this.seatSummary as |m|}}<span>{{m.label}} <b>{{m.value}}</b></span>{{/each}}</div>

                <p class="sl-muted">{{if this.currentSeat.angler_label this.currentSeat.angler_label ""}}{{#if this.display.fish_count}} · {{this.currentSeat.count}} con toàn chương trình{{/if}}</p>
              </div>
              <button class="sl-btn" type="button" {{on "click" this.clearSeat}}>Bỏ chọn</button>
            </div>
            {{#if this.showManage}}{{#if this.currentSeat.occupied}}{{#if this.currentSeat.session_starts_at}}<p class="sl-muted">Ca hiện tại: {{this.currentSeat.session_fish_count}} con (theo giờ lên cá trong ca)</p>{{/if}}{{/if}}{{/if}}
            {{#if this.showManage}}<SpontaneousGifts @data={{this.data}} @seat={{this.currentSeat}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} />{{/if}}
            {{#if this.canMove}}<button class="sl-btn" type="button" {{on "click" this.toggleMove}}>{{if this.currentSeat.reserved "Đổi ô đặt trước" "Đổi ô"}}</button>{{/if}}
            {{#if this.moveOpen}}<form class="sl-session-form" {{draftForm this.draftScope this.moveKey true}} {{on "submit" this.moveSeat}}><label>Ô đích<select name="target_seat" required><option value="">Chọn ô trống</option>{{#each this.vacantSeats as |s|}}<option value={{s.number}}>Ô {{s.number}}</option>{{/each}}</select></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Xác nhận đổi ô</button></form>{{/if}}
            {{#if this.canManageSeats}}
              {{#if this.currentSeat.occupied}}
                <div class="sl-header-actions">
                  {{#if this.canReport}}<button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" (fn this.openWeigh this.currentSeat.number)}}>+ Báo cá ô {{this.currentSeat.number}}</button>{{/if}}
                  {{#if this.currentSeat.session_ends_at}}<button type="button" class="sl-btn sl-primary" {{on "click" (fn this.openSession "extend_session")}}>Nối ca</button>{{/if}}
                  <button type="button" class="sl-btn" {{on "click" (fn this.openSession "edit_session")}}>Sửa giờ ca</button>
                  {{#if this.currentSeat.expired}}<button type="button" class="sl-btn" {{on "click" (fn this.openSession "new_session")}}>Nhận ca mới / Đổi ô</button>{{/if}}
                  <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.checkOut this.currentSeat.number)}}>Trả ô</button>
                </div>
                <p class="sl-muted">Vào ca: {{if this.seatStartLabel this.seatStartLabel "Chưa nhập"}} · Hết ca: {{if this.seatEndLabel this.seatEndLabel "Chưa nhập"}} · {{this.currentSeat.session_label}}</p>
                {{#if this.sessionFormOpen}}
                  <form class="sl-session-form" {{draftForm this.draftScope this.activeSeatKey true}} {{on "submit" this.saveSession}}>
                    {{#if this.sessionEditing}}<label class="sl-session-field sl-session-field-wide"><span>Tên hiển thị</span><input name="angler_label" maxlength="50" value={{this.currentSeat.angler_label}} /></label>{{/if}}
                    {{#if this.sessionNew}}
                      <label class="sl-session-field sl-session-field-wide"><span>Ô cho ca mới</span>
                        <select name="target_seat" required>
                          <option value={{this.currentSeat.number}}>Giữ ô {{this.currentSeat.number}}</option>
                          {{#each this.vacantSeats as |s|}}<option value={{s.number}}>Ô {{s.number}}</option>{{/each}}
                        </select>
                      </label>
                    {{/if}}
                    {{#if this.sessionStartVisible}}<label class="sl-session-field"><span>Vào ca (giờ Việt Nam)</span><input type="datetime-local" {{timeFields}} name="session_starts_at" required value={{this.sessionStart}} {{on "input" this.setSessionStart}} /></label>{{/if}}
                    <label class="sl-session-field"><span>Hết ca (giờ Việt Nam)</span><input type="datetime-local" {{timeFields}} name="session_ends_at" required value={{this.sessionEnd}} {{on "input" this.setSessionEnd}} /></label>
                    <div class="sl-header-actions">
                      <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 5)}}>+5 giờ</button>
                      <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 6)}}>+6 giờ</button>
                      <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 10)}}>+10 giờ</button>
                      <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 12)}}>+12 giờ</button>
                    </div>
                    {{#if this.sessionExtending}}<p class="sl-muted">Nối ca tại đúng ô, không đổi chỗ. Mốc cộng giờ tính từ giờ hết ca hiện tại.</p>{{/if}}
                    <div class="sl-session-submit-actions"><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>{{this.sessionModeLabel}}</button></div>
                  </form>
                {{/if}}
              {{else}}
                <div class="sl-header-actions">
                  <button class="sl-btn" type="button" {{on "click" this.toggleReservation}}>{{if this.currentSeat.reserved "Sửa đặt trước" "Đặt trước ô"}}</button>
                  {{#if this.currentSeat.reserved}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.unreserveSeat}}>Hủy đặt trước</button>{{/if}}
                </div>
                {{#if this.currentSeat.reserved}}<p class="sl-muted">Đã đặt: {{this.currentSeat.reservation_name}} · {{this.currentSeat.reservation_at}} · {{this.currentSeat.reservation_note}}</p>{{/if}}
                {{#if this.showReservation}}
                  <form class="sl-session-form" {{draftForm this.draftScope this.reserveKey true}} {{on "submit" this.reserveSeat}}>
                    <label class="sl-session-field"><span>Tên người đặt (riêng tư)</span><input name="reservation_name" maxlength="100" value={{this.currentSeat.reservation_name}} /></label>
                    <label class="sl-session-field"><span>Giờ đến dự kiến</span><input type="datetime-local" {{timeFields}} name="reservation_at" value={{this.currentSeat.reservation_at}} /></label>
                    <label class="sl-session-field sl-session-field-wide"><span>Ghi chú riêng</span><input name="reservation_note" maxlength="250" value={{this.currentSeat.reservation_note}} /></label>
                    <div class="sl-header-actions"><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Lưu đặt trước</button><button class="sl-btn" type="button" {{on "click" this.toggleReservation}}>Đóng</button></div>
                  </form>
                {{/if}}
                <div class="sl-header-actions"><button class="sl-btn sl-primary" type="button" {{on "click" this.toggleReceive}}>Nhận ô / Đang câu</button>{{#if this.canReport}}<button class="sl-btn" type="button" {{on "click" (fn this.openWeigh this.currentSeat.number)}}>Báo cá ô này</button>{{/if}}</div>
                {{#if this.receiveOpen}}<form class="sl-session-form" {{draftForm this.draftScope this.receiveKey true}} {{on "submit" this.checkIn}}>
                  <label class="sl-session-field sl-session-field-wide"><span>Tên hiển thị công khai (không bắt buộc, tối đa 50 ký tự)</span>
                    <input name="angler_label" maxlength="50" placeholder="Ví dụ: Anh Nam / Cần thủ A" value={{this.currentSeat.reservation_name}} />
                  </label>
                  <label class="sl-session-field"><span>Vào ca (giờ Việt Nam)</span><input type="datetime-local" {{timeFields}} name="session_starts_at" required value={{this.sessionStart}} {{on "input" this.setSessionStart}} /></label>
                  <label class="sl-session-field"><span>Hết ca (giờ Việt Nam)</span><input type="datetime-local" {{timeFields}} name="session_ends_at" required value={{this.sessionEnd}} {{on "input" this.setSessionEnd}} /></label>
                  <div class="sl-header-actions">
                    <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 5)}}>5 giờ</button>
                    <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 6)}}>6 giờ</button>
                    <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 10)}}>10 giờ</button>
                    <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 12)}}>12 giờ</button>
                  </div>
                  <div class="sl-session-submit-actions">
                    <button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Nhận ô / Đang câu</button>
                    {{#if this.canReport}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.openWeigh this.currentSeat.number)}}>Báo cá ô này</button>{{/if}}
                  </div>
                </form>{{/if}}
              {{/if}}
            {{/if}}
            {{#if this.isSettling}}{{#if this.canReport}}<button class="sl-btn sl-primary" type="button" {{on "click" (fn this.openWeigh this.currentSeat.number)}}>Báo cá ô này</button>{{/if}}{{/if}}

            {{#if this.currentSeat.photo_url}}<a class="sl-btn" href={{this.currentSeat.photo_url}} target="_blank" rel="noopener noreferrer">📷 Xem ảnh cân mới nhất</a>{{/if}}
            {{#if this.showHistory}}<button class="sl-btn" type="button" {{on "click" this.toggleSeatHistory}}>Lịch sử lên cá / ô</button>
              {{#if this.seatHistoryOpen}}<div class="sl-seat-history">{{#each this.seatHistory key="id" as |r|}}<p>{{r.clock}} · {{r.species}} · {{r.weight_label}}</p>{{else}}<p>Chưa có lượt cân.</p>{{/each}}
                {{#if this.showManage}}{{#each this.seatEvents as |e|}}{{#if e.selected}}<p>{{e.time_label}} · {{e.label}}</p>{{/if}}{{/each}}{{/if}}
              </div>{{/if}}{{/if}}
            <p class="sl-muted">Nối ca không đổi ô. Ca mới/trả ô không di chuyển kết quả cân cũ.</p>
          </div></div>
        {{/if}}
        <p class="sl-muted">Trạng thái có người ngồi do chủ hồ nhận/trả ô. Thành tích cân cá là lịch sử độc lập.</p>
      </section>{{/if}}

      {{#if this.showManage}}
        <details class="sl-panel sl-management sl-management-drawer" id="sorae-management-section">
          <summary>Điều hành của chủ hồ</summary>
          <div class="sl-management-body">
            {{#if this.canChangeCount}}
              <div class="sl-session-alert">
                <div class="sl-section-head"><h3>Quản lý ca câu</h3><button type="button" class="sl-btn sl-icon-btn" aria-label="Chuông hết ca" title="Chuông hết ca" aria-pressed={{this.alertSound}} {{on "click" this.toggleSessionSound}}>{{if this.alertSound "🔔" "🔕"}}</button></div>
                <div class="sl-alert-metrics"><div><span>Đang câu</span><strong>{{this.data.occupied_count}}</strong></div><div data-level="soon"><span>Sắp hết ca</span><strong>{{this.warningCount}}</strong></div><div data-level="expired"><span>Quá giờ</span><strong>{{this.expiredCount}}</strong></div></div>
                <div class="sl-session-warnings">
                  {{#each this.alertSeats key="number" as |s|}}<button type="button" class="sl-session-alert-row" data-session={{s.session_state}} {{on "click" (fn this.focusAlert s.number)}}><strong>Ô {{s.number}} {{s.angler_label}}</strong><span>{{s.session_label}}</span></button>{{else}}<p class="sl-muted">Chưa có ô sắp hết giờ.</p>{{/each}}
                </div>
                <p class="sl-muted">Cảnh báo trước {{this.data.seat_warning_minutes}} phút; chuông hoạt động khi mở trang. Hết ca không tự trả ô.</p>
              </div>
              <form class="sl-inline-form sl-compact-count" {{draftForm this.draftScope "manual-count"}} {{on "submit" this.saveCount}}>
                <label>Số ô đã đặt<input name="manual_count" type="number" required min={{this.data.booked_count}} max={{this.data.capacity}} step="1" value={{this.draftCount}} {{on "input" this.setCount}} /></label>
                <button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>Cập nhật</button>
              </form>
            {{/if}}
            <div class="sl-management-links">
              <a class="sl-btn" href="#sorae-seat-section"><span>▦</span>Ô và ca câu</a>
              <a class="sl-btn" href="#sorae-gift-section"><span>🎁</span>Rung &amp; quà</a>
              <a class="sl-btn" href="#sorae-award-media"><span>▧</span>Logo và ảnh</a>
              {{#if this.data.can_edit}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" @onEdit}}><span>✎</span>Chỉnh sửa giải</button>{{/if}}
              <a class="sl-btn" href="#sorae-privacy-settings" {{on "click" this.revealPrivacy}}><span>⚿</span>Quyền riêng tư</a>
              <a class="sl-btn" href="#sorae-change-log"><span>↶</span>Lịch sử sửa</a>
            </div>
            <div id="sorae-privacy-settings"><Privacy @item={{this.data}} @onRefresh={{this.refreshPrivacy}} /></div>
            <details class="sl-export"><summary>⬇ Xuất dữ liệu CSV</summary><div class="sl-header-actions"><a class="sl-btn" href={{this.reportPath}}>Lượt cân</a><a class="sl-btn" href={{this.seatReportPath}}>Ô câu</a><a class="sl-btn" href={{this.giftReportPath}}>Quà tặng</a></div></details>
            {{#if this.isOpen}}<button type="button" class="sl-btn sl-danger-action" disabled={{this.busy}} {{on "click" (fn this.transition "cancelled")}}>Hủy giải</button>{{/if}}
          </div>
        </details>
      {{/if}}

      {{#if this.data.competition}}
      {{#if this.showGiftSection}}
        <Gifts @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} />
        <section class="sl-panel" data-tv-section="awards"><SpontaneousGifts @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} /></section>
      {{/if}}
      {{/if}}
      {{#if this.showRanking}}{{#if this.showMost}}
        <section class="sl-panel" id="sorae-count-ranking-section" data-tv-section="ranking">
          <div class="sl-section-head"><h2>Xếp hạng số cá đủ điều kiện</h2><span class="sl-muted">{{if this.isFinished "Chính thức" "Tạm thời"}}</span></div>
          <div class="sl-table-wrap">
            <table class="sl-table">
              <thead><tr><th>Hạng</th><th>Ô</th><th>Số cá đủ điều kiện</th></tr></thead>
              <tbody>
                {{#each this.countRanking as |r|}}<tr><td>{{r.rank}}</td><td><strong>Ô {{r.seat}}</strong></td><td>{{r.fish_count}} con</td></tr>
                {{else}}<tr><td colspan="3">Chưa có cá đủ điều kiện.</td></tr>{{/each}}
              </tbody>
            </table>
          </div>
          <p class="sl-muted">Theo tiêu chí hạng mục Nhiều cá đầu tiên (nếu có), nếu không theo điều kiện chung. Người nhận giải có thể khác hạng 1 nếu mỗi ô chỉ nhận một giải.</p>
        </section>
      {{/if}}
      {{/if}}
      <div class="sl-results-grid" data-tv-section="ranking">
        {{#if this.showWeightRanking}}
        <section class="sl-panel sl-ranking-panel" id="sorae-ranking-section">
          <div class="sl-section-head"><h2>{{this.rankingTitle}}</h2><span class="sl-muted">{{if this.isFinished "Chính thức" "Tạm thời"}}</span></div>
          <p class="sl-muted">{{this.eligibleText}}</p>
          <div class="sl-table-wrap">
            <table class="sl-table">
              <thead><tr><th>Hạng</th><th>Ô</th><th>Trọng lượng</th><th>Giờ cân</th></tr></thead>
              <tbody>
                {{#each this.ranking as |r|}}
                  <tr data-rank={{r.rank}} data-latest={{r.latest}}>
                    <td><span class="sl-ranking-medal">{{r.rank}}</span></td>
                    <td><strong>Ô {{r.seat}}</strong>{{#if r.latest}}<small class="sl-latest-chip">{{r.latestLabel}}</small>{{/if}}</td>
                    <td class="sl-weight">{{r.weight_label}}</td><td>{{r.clock}}</td>
                  </tr>
                {{else}}
                  <tr><td colspan="4">Chưa có lượt cân hợp lệ.</td></tr>
                {{/each}}
              </tbody>
            </table>
          </div>
          {{#if this.tv}}<p class="sl-muted">Màn hình TV hiển thị tối đa 10 hạng. Mở trang giải để xem toàn bộ.</p>{{/if}}
        </section>
        {{/if}}
        {{#if this.showHistory}}<section class="sl-panel sl-history-panel" id="sorae-history-section">
          <div class="sl-section-head"><h2>{{this.selectedSeatLabel}}</h2>{{#if this.activeSeat}}<button class="sl-btn" type="button" {{on "click" this.clearSeat}}>Tất cả</button>{{/if}}</div>
          {{#if this.correction}}
            <form class="sorae-correction-form" {{draftForm this.draftScope this.correctionKey true}} {{on "submit" this.saveCorrection}}>
              <h3>Đính chính lượt cân số {{this.correction.id}}</h3>
              <div class="sorae-correction-grid">
                <label>Ô câu<input name="seat" type="number" min="1" max={{this.data.capacity}} required value={{this.correction.seat}} /></label>
                {{#unless this.countOnly}}<label>Trọng lượng (kg)<input name="weight_kg" type="number" min="0.001" max="1000" step="0.001" required={{this.weightRequired}} value={{this.correction.weight_kg}} /></label>{{/unless}}
                <label>Loại cá<input name="species" required maxlength="80" value={{this.correction.species}} /></label>
                <label>Giờ ghi nhận / cân<input type="datetime-local" {{timeFields}} name="weighed_at" required value={{this.correction.weighed_local}} /></label>
                <label>Giờ lên cá<input type="datetime-local" {{timeFields}} name="caught_at" required value={{this.correction.caught_local}} /></label>
              </div>
              <label>Ghi chú công khai<input name="weigh_note" maxlength="250" value={{this.correction.weigh_note}} /></label>
              <label>Lý do đính chính<input name="reason" minlength="3" maxlength="200" required /></label>
              <div class="sl-header-actions"><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Lưu đính chính</button><button class="sl-btn" type="button" {{on "click" this.closeCorrection}}>Bỏ qua</button></div>
              <p class="sl-muted">Giữ ảnh và nhật ký cũ. Bảng xếp hạng được tính lại theo kết quả đã sửa.</p>
            </form>
          {{/if}}
          <div class="sl-history">
            {{#each this.history key="id" as |r|}}
              <article class="sl-history-item" data-latest={{r.latest}} data-voided={{r.voided}}>
                {{#if r.photo_url}}
                  <a href={{r.photo_url}} target="_blank" rel="noopener noreferrer"><img src={{r.photo_url}} alt="Ảnh xác nhận lượt cân" loading="lazy" /></a>
                {{else}}
                  <div class="sl-no-photo" aria-label="Không có ảnh">⚖</div>
                {{/if}}
                <div>
                  <div class="sl-history-title"><strong>Ô {{r.seat}} <span class="sl-history-weight">{{r.weight_label}}</span></strong>{{#if r.latest}}<small class="sl-latest-chip">{{r.latestLabel}}</small>{{/if}}</div>
                  <span class="sl-history-meta">{{r.species}} · Lên cá {{r.caught_clock}}{{#if r.has_weight}} · Cân {{r.clock}}{{else}} · Ghi nhận {{r.clock}}{{/if}}</span>{{#if r.weigh_note}}<span class="sl-weigh-note">{{r.weigh_note}}</span>{{/if}}
                  {{#if r.voided}}<small class="sl-invalid">Đã hủy: {{r.void_reason}}</small>{{else if r.qualified}}<small class="sl-verified">✓ Nhà hồ xác nhận</small>{{else}}<small class="sl-invalid">Không đạt điều kiện chung: {{r.qualification_note}}</small>{{/if}}
                  {{#if r.can_void}}<button type="button" class="sl-text-btn" disabled={{this.busy}} {{on "click" (fn this.openCorrection r)}}>Đính chính</button><button type="button" class="sl-text-btn" disabled={{this.busy}} {{on "click" (fn this.voidWeighing r.id)}}>Hủy báo cá</button>{{/if}}
                </div>
              </article>
            {{else}}
              <p class="sl-muted">Chưa có lượt cân.</p>
            {{/each}}
          </div>
          <p class="sl-muted">{{if this.tv "6" "50"}} lượt gần nhất; chọn một ô để xem riêng nhật ký.</p>
        </section>{{/if}}
      </div>

      {{#if this.showManage}}
        <section class="sl-panel">
          <details class="sl-seat-events">
            <summary>Nhật ký nhận ô / nối ca / ca mới / trả ô (20 thao tác gần nhất)</summary>
            {{#each this.seatEvents as |e|}}
              <div class="sl-seat-event">{{e.time_label}} · {{e.label}} · Ô {{e.seat}}{{#if e.target_seat}} → Ô {{e.target_seat}}{{/if}} {{#if e.angler_label}} · {{e.angler_label}}{{/if}}{{#if e.session_end_label}} · Hết ca {{e.session_end_label}}{{/if}}</div>
            {{else}}<p class="sl-muted">Chưa có thao tác nhận chỗ.</p>{{/each}}
          </details>
        </section>
      {{/if}}

      {{#if this.showManage}}<section class="sl-panel" id="sorae-change-log"><ChangeLog @entries={{this.data.change_logs}} /></section>{{/if}}
      <div id="sorae-award-media" data-tv-section="gallery">{{#if this.tv}}{{#if this.canShare}}<TournamentQR @path={{this.sharePath}} @always={{true}} @live={{true}} />{{/if}}{{/if}}<TournamentMedia @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} @live={{true}} /></div>
      {{#unless this.tv}}
        <div class="sl-info-grid" id="sorae-info-section">
          {{#if this.display.location}}<section class="sl-panel"><h2>Giá ca câu</h2><p class="sl-pre">{{this.fee}}</p></section>{{/if}}
          {{#if this.display.rules}}<details class="sl-panel"><summary>Điều lệ giải</summary><RulesContent @plain={{this.data.rules}} @blocks={{this.data.rules_blocks}} @html={{this.data.rules_html}} />{{#if this.data.prizes}}<h3>Giải thưởng khác</h3><p class="sl-pre">{{this.data.prizes}}</p>{{/if}}</details>{{/if}}
        </div>
      {{/unless}}
      {{#if this.canReport}}
        <button type="button" class="sl-fab" id="sorae-report-fab" disabled={{this.busy}} {{on "click" (fn this.openWeigh 0)}}>+ Báo cá / Cân cá</button>
      {{/if}}
      {{#if this.showWeigh}}
        <div class="sl-modal-backdrop">
          <section class="sl-modal" role="dialog" aria-modal="true" aria-labelledby="sorae-weigh-title" {{on "keydown" this.modalKeydown}}>
            <div class="sl-section-head"><h2 id="sorae-weigh-title">Báo cá / Cân cá</h2><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.closeWeigh}}>Đóng</button></div>
            {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
            <form class="sl-weight-form" {{draftForm this.draftScope "weigh" true}} {{on "sorae-restore" this.restoreWeighDraft}} {{on "submit" this.saveWeighing}}><input type="hidden" name="request_key" value={{this.weighKey}} /><fieldset disabled={{this.weighLocked}}>
              <div class="sl-fields">
                <label>Ô số
                  <select id="sorae-weigh-seat" name="seat" required value={{this.draftSeat}} {{on "change" this.setWeighSeat}}>
                    <option value="">Chọn ô câu</option>
                    {{#each this.weighOptions key="number" as |s|}}<option value={{s.number}} selected={{s.initial}}>{{s.label}}</option>{{/each}}
                  </select>
                </label>
                {{#if this.canBatch}}<div class="sl-fish-quantity"><label for="sorae-fish-quantity">Số cá vừa lên</label><div><button type="button" class="sl-btn" aria-label="Giảm số cá" {{on "click" (fn this.adjustFishQuantity -1)}}>−</button><input id="sorae-fish-quantity" name="fish_quantity" type="number" required min="1" max="50" step="1" value="1" inputmode="numeric" /><button type="button" class="sl-btn" aria-label="Tăng số cá" {{on "click" (fn this.adjustFishQuantity 1)}}>+</button></div></div>{{/if}}
                {{#unless this.countOnly}}<label>Trọng lượng (kg){{#unless this.weightRequired}} – bỏ trống nếu chưa cân{{/unless}}<input name="weight_kg" type="number" required={{this.weightRequired}} min="0.001" max="1000" step="0.001" placeholder="7.09" inputmode="decimal" /></label>{{/unless}}
                <label>Loại cá (nếu có)<input name="species" maxlength="80" value={{this.data.qualifying_species}} placeholder="Cá chép" /></label>
                <label>Giờ ghi nhận / cân (bỏ trống = hiện tại)<input name="weighed_at" type="datetime-local" {{timeFields}} /></label>
                <label>Giờ lên cá (bỏ trống = giống giờ ghi nhận)<input name="caught_at" type="datetime-local" {{timeFields}} /></label>
              </div>
              <label class="sorae-late-confirm"><input type="checkbox" name="late_confirm" value="true" /> Nhà hồ xác nhận cá lên đúng giờ thi đấu nếu cân sau giờ kết thúc.</label>
              <label>Ghi chú ngắn (công khai, tối đa 250 ký tự)<input name="weigh_note" maxlength="250" placeholder="Ví dụ: Cân tại ô, tiếp tục thả cá" /></label>
              <div class="sl-photo-chooser">
                <label class="sl-photo-pick">📷 Chụp ảnh cân cá
                  <input id="sorae-camera-photo" name="camera_photo" type="file" accept="image/*" capture="environment" {{on "change" this.photoChange}} />
                </label>
                <label class="sl-photo-pick">Chọn ảnh từ máy
                  <input id="sorae-library-photo" name="library_photo" type="file" accept="image/*" {{on "change" this.photoChange}} />
                </label>
              </div>
              {{#if this.photoBusy}}<p class="sl-muted" role="status">Đang nén ảnh trên thiết bị…</p>{{/if}}
              {{#if this.photoError}}<p class="sl-warning">{{this.photoError}}</p><button type="button" class="sl-btn" {{on "click" this.clearPhoto}}>Xóa ảnh lỗi</button>{{/if}}
              {{#if this.photoData}}
                <div class="sl-photo-preview"><img src={{this.photoData}} alt="Ảnh minh chứng sẽ tải lên" /><div><strong>{{this.selectedFile}}</strong><p class="sl-muted">{{this.photoInfo}}</p><button class="sl-btn" type="button" {{on "click" this.clearPhoto}}>Bỏ ảnh</button></div></div>
              {{/if}}
              <p class="sl-muted">{{if this.data.photo_required "Bắt buộc có ảnh." "Ảnh không bắt buộc."}} Nhà hồ xác nhận cá lên trong thời gian tính giải, không nhốt rọng. Cá có cân phải báo từng con; báo nhiều con chỉ khi không nhập trọng lượng. Ảnh được giảm kích thước trên điện thoại, có thể được xem theo quyền hiển thị; không tải ảnh nhạy cảm. Nếu ô chưa nhận chỗ thì báo cá không tự nhận chỗ.</p>
              </fieldset>
              {{#if this.uploadProgress}}<div class="sl-upload-progress" role="status"><strong>{{this.progressLabel}}</strong><progress max="100" value={{this.progressPercent}}></progress><p>{{this.progressPercent}}% · {{this.progressBytes}}</p><p>Tốc độ: {{this.progressSpeed}} · Còn khoảng: {{this.progressETA}}</p></div>{{/if}}
              <button type="submit" class="sl-btn sl-primary sl-submit" disabled={{this.submittingPhoto}}>{{if this.busy "Đang xử lý…" (if this.uploadFailed "Thử lại" "Nhà hồ xác nhận & báo cá")}}</button>
            </form>
          </section>
        </div>
      {{/if}}
      <footer class="sl-footer">SORAE TRỰC TIẾP · Đồng bộ khoảng 10 giây khi không nhập liệu · {{if this.sync_error "Đang kết nối lại" "Đang đồng bộ"}}</footer>
      {{/if}}
    </section>
  </template>
}
