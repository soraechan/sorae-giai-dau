import { getOwner } from "@ember/application";
import DateTime from "./sorae-datetime";
import { draftForm, scopeFor, clearDraft, visibleEditor } from "../lib/sorae-drafts";
import { sectionNav, continuousNav } from "../lib/sorae-section-nav";
import Privacy from "./sorae-privacy";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";

const formatKg = (g) => g == null ? "—" : (g / 1000).toLocaleString("vi-VN", { maximumFractionDigits: 3 }) + " kg";
const rankText = (rank) => rank ? (({1:"🥇",2:"🥈",3:"🥉"})[rank] ? ({1:"🥇",2:"🥈",3:"🥉"})[rank]+" "+rank : "#"+rank) : "";
// Presentation only: compact a server-provided session label without changing
// participation identity, chronological rank, date or privacy settings.
function rankDisplayRow(row){
  const label=String(row.session_label||"").trim();
  const ca=label.match(/^(Ca \d+)\s*·\s*/);
  let timing=ca?label.slice(ca[0].length):label;
  const range=timing.match(/^Vào (\d{2}\/\d{2}) (\d{2}:\d{2}) · Ra (\d{2}\/\d{2}) (\d{2}:\d{2})$/);
  if(range)timing=range[1]===range[3]?range[1]+" · "+range[2]+" – "+range[4]:range[1]+" "+range[2]+" → "+range[3]+" "+range[4];
  const active=timing.match(/^Vào (\d{2}\/\d{2}) (\d{2}:\d{2}) · Chưa trả ô$/);
  if(active)timing=active[1]+" · Vào "+active[2]+" · Chưa trả ô";
  return {...row,rankCa:row.session_ca||ca?.[1]||"",rankSessionTime:timing};
}
const prizeText = (value) => {
  const raw=String(value??"").trim();
  return /^\d+$/.test(raw) && Number.isSafeInteger(Number(raw)) ? Number(raw).toLocaleString("vi-VN")+" đ" : raw;
};
const formatTime = (iso) => iso ? new Date(iso).toLocaleTimeString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh", hour: "2-digit", minute: "2-digit", hourCycle: "h23" }) : "";

import { compressPhoto } from "../lib/sorae-photo";
import TournamentMedia from "./sorae-tournament-media";
import ShareTournament from "./sorae-share-tournament";
import RulesContent from "./sorae-rules-content";
import PrizePhoto from "./sorae-prize-photo";
import ChangeLog from "./sorae-change-log";
import SpontaneousGifts from "./sorae-spontaneous-gifts";
import { uploadWeighing } from "../lib/sorae-upload-progress";
import Gifts from "./sorae-gifts";
import BulkWeight from "./sorae-bulk-weight";
import CompetitionEntries from "./sorae-competition-entries";
import TournamentQR from "./sorae-tournament-qr";

export default class LiveBoard extends Component {
  @tracked data;
  @tracked ownerPanelChoice="";
  @tracked publicPanelChoice="overview";
  get continuous(){return !this.tv&&!this.args.onlyWeigh&&(!this.showManage||this.managerUnified);}
  get publicTabs(){const defs=this.ownerTabDefs.filter(t=>!["prepare","operations"].includes(t.key));if(this.showRoster)defs.push({key:"roster",icon:"👥",label:"Danh sách thi đấu"});const order=["awards","seats","ranking","history","gifts","roster","gallery","info"];return defs.sort((a,b)=>order.indexOf(a.key)-order.indexOf(b.key));}
  get continuousTabs(){return this.showManage?this.ownerTabs.map(t=>t.key==="operations"?{...t,icon:"↶",label:"Nhật ký quản lý"}:t):this.publicTabs;}
  get latestPublicFish(){return this.history.slice(0,1);}

  get publicPanel(){return this.publicPanelChoice;}
  @tracked publicRankChoice="";
  get publicRankDefs(){return [...(this.showWeightRanking?(this.multiRanking?this.categoryRankings.map(g=>({key:"category-"+(g.key||g.kind),label:g.title.replace(/^Xếp hạng /,"")})):[{key:"weight",label:"Trọng lượng"}]):[]),...(this.showMost?[{key:"count",label:"Nhiều cá"}]:[])];}
  get publicRankKey(){return this.publicRankDefs.some(t=>t.key===this.publicRankChoice)?this.publicRankChoice:this.publicRankDefs[0]?.key||"weight";}
  get publicRankOptions(){return this.publicRankDefs.map(t=>({...t,active:t.key===this.publicRankKey}));}
  get publicRank(){return this.publicRankKey==="count"?"count":"weight";}
  @action selectPublicRank(key){this.publicRankChoice=key;}
  @action selectPublicPanel(key){if(this.continuous){this.scrollSection(key);return;}this.publicPanelChoice=key;this.activeSeat=null;}
  scrollSection(key){const root=document.getElementById(this.args.preview?"sorae-public-detail":"sorae-live-detail");root?.querySelector('.sl054-nav [data-key="'+key+'"]')?.click();}
  get publicRecent(){return this.history.slice(0,3);}
  @tracked publicSeatQuery="";
  @action searchPublicSeat(e){this.publicSeatQuery=e.target.value.trim();}

  get ownerPhase(){return this.isOpen?"prepare":this.isRunning?"live":(this.isSettling||this.isFinished)?"finish":"other";}
  get ownerTabDefs(){
    const tabs=[];
    if(this.data.competition&&!this.managerUnified)tabs.push({key:"prepare",icon:"📋",label:"Quản lý giải đấu"});
    tabs.push({key:"operations",icon:"⚙",label:this.managerUnified?"Thiết lập":"Điều hành"});
    if(this.showSeats&&(!this.showManage||!this.managerUnified))tabs.push({key:"seats",icon:"▦",label:"Sơ đồ ô"});
    if(this.showAwards)tabs.push({key:"awards",icon:"🏆",label:"Giải thưởng"});
    if(this.showGiftSection)tabs.push({key:"gifts",icon:"🎁",label:"Rung & quà"});
    if(this.showRanking)tabs.push({key:"ranking",icon:"≡",label:"Xếp hạng"});
    if(this.showHistory)tabs.push({key:"history",icon:"🐟",label:"Nhật ký cá"});
    if(this.showGalleryLink)tabs.push({key:"gallery",icon:"▧",label:"Ảnh"});
    if(this.display.rules||this.display.location)tabs.push({key:"info",icon:"▤",label:"Điều lệ giải"});
    return tabs;
  }
  get ownerPanel(){
    if(!this.showManage)return "";
    const defaultPanel=this.ownerPhase==="prepare"&&this.data.competition&&!this.managerUnified?"prepare":"operations";
    return this.ownerTabDefs.some(t=>t.key===this.ownerPanelChoice)?this.ownerPanelChoice:defaultPanel;
  }
  get ownerTabs(){return this.ownerTabDefs.map(t=>({...t,active:t.key===this.ownerPanel}));}
  get ownerPhaseLabel(){return ({prepare:"Chuẩn bị",live:"Đang điều hành",finish:this.isFinished?"Kết quả chính thức":"Tổng kết",other:"Quản lý chương trình"})[this.ownerPhase];}
  @action selectOwnerPanel(key){if(!this.busy&&!this.showWeigh){if(this.continuous)this.scrollSection(key);else this.ownerPanelChoice=key;}}

  @tracked busy = false;
  @tracked seatDisplay = "";
  @tracked ownerSeatRange=0; @tracked ownerAllSeats=false; @tracked ownerSeatFilter="all";
  get ownerSeatGroups(){return Array.from({length:Math.ceil(this.data.capacity/40)},(_,i)=>({i,label:(i*40+1)+"–"+Math.min((i+1)*40,this.data.capacity),active:i===this.ownerSeatRange&&!this.ownerAllSeats}));}
  ownerSeatState(s){return s.excluded?"excluded":s.occupied?(s.session_state==="expired"||s.expired?"late":["urgent","soon"].includes(s.session_state)?"soon":"active"):s.reserved?"reserved":s.supplemented?"supplemented":"empty";}
  get ownerSeatCounters(){const rows=this.visibleSeats;return [["all","Tất cả"],["active","Đang câu"],["soon","Sắp hết"],["late","Quá giờ"],["reserved","Đã đặt"],["excluded","Đã khóa"],["empty","Trống"],...(rows.some(s=>s.supplemented)?[["supplemented","Đã bổ sung"]]:[])].map(([key,label])=>({key,label,count:rows.filter(s=>key==="all"||this.ownerSeatState(s)===key).length,active:this.ownerSeatFilter===key}));}
  get ownerGridRows(){return this.visibleSeats.filter(s=>this.ownerAllSeats||(s.number>this.ownerSeatRange*40&&s.number<=(this.ownerSeatRange+1)*40)).map(s=>({...s,ownerState:this.ownerSeatState(s),dimmed:this.ownerSeatFilter!=="all"&&this.ownerSeatState(s)!==this.ownerSeatFilter}));}
  get gridRows(){return this.showManage?this.ownerGridRows:this.tv?this.visibleSeats:this.visibleSeats.filter(s=>this.publicSeatQuery?String(s.number)===this.publicSeatQuery:this.ownerAllSeats||(s.number>this.ownerSeatRange*40&&s.number<=(this.ownerSeatRange+1)*40));}
  @action changeOwnerSeatRange(i){this.ownerSeatRange=i;this.ownerAllSeats=false;}
  @action toggleOwnerAllSeats(){this.ownerAllSeats=!this.ownerAllSeats;}
  @action filterOwnerSeats(k){this.ownerSeatFilter=this.ownerSeatFilter===k?"all":k;}

  @tracked catchGift = "";
  @tracked lateConfirmed = false;
  @tracked lateReport = false;
  @tracked weighDraftKey = "weigh";
  @tracked receiveSupplement = false;
  @tracked supplementConfirmed = false;
  @tracked quickSupplementConfirmed = false;
  @tracked weighCaught = "";
  @tracked weighNote = "";
  @tracked weighWeight = "";
  @tracked weighTime = false;
  @tracked weighUnit = "kg";
  @tracked weighQuantity = 1;
  @tracked weighWhen = "";
  @tracked weighSuccess = null;
  @tracked startEdit = false;
  @tracked endEdit = false;
  @tracked durationHours = 5;
  @tracked durationInput = "5";
  // Form values belong to the open editor, never to the 1-second scoreboard.
  @tracked seatDraft = { receiveName:"", reservationName:"", reservationNote:"", sessionName:"" };
  @tracked awardDraft = { seat:"", recipient:"", note:"" };
  @tracked weighSpecies = "";
  @tracked weighSpeciesCustom = false;
  @action setSeatField(field,e){this.seatDraft={...this.seatDraft,[field]:e.target.value};}
  @action setAwardField(field,e){this.awardDraft={...this.awardDraft,[field]:e.target.value,...(field==="seat"?{session_key:""}:{})};}
  @action toggleAwardTime(e){
    this.awardDraft={...this.awardDraft,award_time_enabled:e.target.checked};
  }
  @action setAwardClock(e){
    // A mobile numeric keyboard need not provide a colon: 0615 becomes 06:15.
    const digits=e.target.value.replace(/[^0-9]/g,"").slice(0,4);
    const value=digits.length>2?digits.slice(0,2)+":"+digits.slice(2):digits;
    e.target.value=value;
    this.awardDraft={...this.awardDraft,award_clock:value};
  }
  get currentAwardLocal(){
    const offset=Number.isFinite(this.offset)?this.offset:0;
    return this.localDate(Date.now()+offset);
  }
  @action useCurrentAwardTime(){
    const value=this.currentAwardLocal;
    this.awardDraft={...this.awardDraft,award_time_enabled:true,award_day:value.slice(0,10),award_clock:value.slice(11,16)};
  }
  @action setSpecies(e){this.weighSpecies=e.target.value;}
  @action setDurationInput(e){this.durationInput=e.target.value;}
  @tracked reservationDate = "";
  @tracked freshUntil = 0;
  @tracked freshAwardKeys = [];
  @tracked freshGift = false;
  get fresh(){return this.now < this.freshUntil;}
  get timerTone(){
    const end=Date.parse(this.data.ends_at_iso),left=end-this.now-this.offset;
    return this.isRunning&&left>0&&left<=60000?"urgent":this.isRunning&&left>0&&left<=600000?"soon":"normal";
  }
  get viewMode(){return this.showManage?"manage":"public";}
  get seatMode(){return this.seatDisplay || "seat";}
  get canSeatWeight(){return !this.countOnly&&(this.display.ranking||this.display.history);}
  get seatModes(){
    const modes=[{key:"seat",label:"Chỗ ngồi"}];
    if(this.display.fish_count)modes.push({key:"fish",label:"Đầu cá"});
    if(this.display.fish_count && this.display.ranking && this.showMost)modes.push({key:"most",label:this.data.points_ranking?"Điểm quy đổi":"Nhiều cá nhất"});
    if(this.canSeatWeight){if(this.showBiggest||this.showManage||!this.showSmallest)modes.push({key:"max",label:"Cá lớn nhất"});if(this.showSmallest||this.showManage)modes.push({key:"min",label:"Cá nhỏ nhất"});}
    if(this.display.gifts&&this.display.gift_history&&this.display.gift_stock)modes.push({key:"gift",label:"Quà đã trao"});
    if(this.display.sessions&&this.display.booked)modes.push({key:"time",label:"Hết ca"});
    if(this.showAwards)modes.push({key:"award",label:"Đang giữ giải"});
    const icons={seat:"▦",fish:"🐟",most:"🏅",max:"⬆",min:"⬇",gift:"🎁",time:"◷",award:"🏆"};
    return modes.map(m=>({...m,icon:icons[m.key],active:m.key===this.seatMode}));
  }
  @tracked fullSeatResults=false;
  @tracked seatPageLimit=5;
  @action setSeatMode(mode){this.seatDisplay=mode;this.fullSeatResults=false;this.seatPageLimit=5;this.seatResultLimit=3;}
  @action moreSeatPage(){this.seatPageLimit+=10;}
  @action resetSeatPage(){this.seatPageLimit=5;}
  get seatListMode(){return this.seatMode==="seat";}
  get seatPageExpanded(){return this.seatPageLimit>5;}
  get moreSeatPageRows(){return this.seatResults.length>this.seatPageLimit;}
  @action toggleSeatResults(){this.fullSeatResults=!this.fullSeatResults;}
  get seatResultTitle(){return this.seatModes.find(m=>m.active)?.label||"Chỗ ngồi";}
  get seatResults(){
    const mode=this.seatMode, rows=this.visibleSeats;
    const ranking=mode==="most"?this.data.count_ranking:mode==="max"||mode==="min"?this.data.category_rankings?.find(g=>g.kind===(mode==="max"?"biggest":"smallest"))?.rows:null;
    if(this.display.ranking&&Array.isArray(ranking)){
      const bySeat=new Map(rows.map(r=>[Number(r.number),r]));
      return ranking.filter(r=>bySeat.has(Number(r.seat))).map((r,i)=>{
        const seat=bySeat.get(Number(r.seat)), metric=mode==="most"?(r.score!=null?r.score+" điểm":r.fish_count+" cá"):formatKg(r.weight_grams);
        return {...seat,resultKey:"rank:"+mode+":"+i,rank:r.rank,rankBadge:rankText(r.rank),metric,secondaryCount:"",countLabel:"",displayName:r.public_angler||"",session_label:r.session_label||"",fishSummary:[],awardLabels:[],session_label_result:r.session_label||""};
      });
    }
    if(["fish","gift","award"].includes(mode)&&this.data.repeated_visit_results?.length){
      const bySeat=new Map(rows.map(r=>[Number(r.number),r])), repeated=new Set(this.data.repeated_visit_results.map(r=>Number(r.seat)));
      const metric=r=>mode==="fish"?r.fish_count:mode==="gift"?r.delivered_gifts:r.award_keys?.length;
      const list=rows.filter(r=>!repeated.has(r.number)).map(r=>({...r,resultKey:"seat:"+r.number,score:mode==="fish"?r.count:mode==="gift"?r.delivered_gifts:r.awardLabels.length}));
      for(const [i,r] of this.data.repeated_visit_results.entries()){
        const seat=bySeat.get(Number(r.seat));if(!seat)continue;
        const score=metric(r)||0;
        list.push({...seat,resultKey:"visit:"+i,score,displayName:r.public_angler||"",session_label:r.session_label||"",fishSummary:[],secondaryCount:"",countLabel:"",metric:score+(mode==="fish"?" cá":mode==="gift"?" 🎁":" giải"),awardLabels:mode==="award"?seat.awardLabels.filter(a=>r.award_keys?.includes(a.key)):[],hasAward:mode==="award"&&score>0});
      }
      return list.filter(r=>r.score>0).sort((a,b)=>b.score-a.score||a.number-b.number).map((r,i)=>({...r,rank:mode==="fish"&&this.display.ranking?i+1:null,rankBadge:mode==="fish"&&this.display.ranking?rankText(i+1):""}));
    }
    const value=s=>mode==="fish"?s.count:mode==="most"?(s.score??s.eligible_fish_count):mode==="max"?s.maxGrams:mode==="min"?s.minGrams:mode==="gift"?s.delivered_gifts:mode==="award"?s.awardLabels.length:mode==="time"?Date.parse(s.session_ends_iso):0;
    const list=rows.filter(s=>mode==="seat"?Boolean(s.occupied||s.reserved||s.supplemented||s.count||s.awardLabels.length):mode==="time"?Boolean(s.occupied&&s.session_ends_iso&&(!this.showManage||["urgent","soon","expired"].includes(s.session_state)||s.expired)):Number(value(s))>0);
    return list.map(r=>({...r,resultKey:"seat:"+r.number})).sort((a,b)=>a.rank&&b.rank?a.rank-b.rank:mode==="seat"?a.number-b.number:["min","time"].includes(mode)?value(a)-value(b)||a.number-b.number:value(b)-value(a)||a.number-b.number);
  }
  @tracked seatResultLimit=3;
  get seatRankingMode(){return ["max","min","most"].includes(this.seatMode);}
  get seatLimitSelected(){return {["v"+this.seatResultLimit]:true};}
  get seatLimit(){return this.showManage&&this.seatMode==="time"?this.seatResults.length:this.seatRankingMode?this.seatResultLimit:this.seatListMode?this.seatPageLimit:8;}
  @action changeSeatLimit(e){const n=Number(e.target.value);if([3,5,10].includes(n)){this.seatResultLimit=n;this.fullSeatResults=false;}}
  get shownSeatResults(){return this.fullSeatResults?this.seatResults:this.seatResults.slice(0,this.seatLimit);}
  get moreSeatResults(){return this.seatResults.length>this.seatLimit;}
  get seatEditorOpen(){return this.receiveOpen||this.showReservation||this.moveOpen||this.sessionFormOpen;}
  get seatTitle(){return this.receiveOpen?(this.receiveSupplement?"Bổ sung ô":"Nhận ô"):this.showReservation?"Đặt trước ô":this.moveOpen?"Đổi ô":this.sessionFormOpen?this.sessionModeLabel:"Ô";}
  get receiveName(){return this.seatDraft.receiveName;}
  get seatStatus(){return this.currentSeat?.excluded?"Không thi đấu":this.currentSeat?.expired?"Quá giờ":this.currentSeat?.occupied?"Đang câu":this.currentSeat?.supplemented?"Đã bổ sung":this.currentSeat?.reserved?"Đã đặt trước":"Trống";}
  @action backSeatEditor(){this.receiveOpen=false;this.showReservation=false;this.moveOpen=false;this.sessionMode="";this.error="";}
  @action editStart(){this.startEdit=!this.startEdit;}
  @action editEnd(){this.endEdit=!this.endEdit;}
  get startText(){return this.sessionStart.replace("T"," · ").replace(/^(\d{4})-(\d{2})-(\d{2})/,"$3/$2/$1");}
  get endText(){return this.sessionEnd.replace("T"," · ").replace(/^(\d{4})-(\d{2})-(\d{2})/,"$3/$2/$1");}
  @action customHours(e){this.durationInput=e.target.value;const n=Number(e.target.value);if(Number.isFinite(n)&&n>=0.25&&n<=168)this.quickHours(n);}
  @action reservationDay(delta){const ms=this.now+this.offset+delta*86400000;const day=this.localDate(ms).slice(0,10);this.reservationDate=day+"T"+(this.reservationDate?.slice(11)||"08:00");}
  @action changeReservation(e){this.reservationDate=e.target.value;}
  speciesNames(raw){return String(raw||"").split(/[,;\r\n/|]+/).map(x=>x.trim().replace(/\s+/g," ")).filter(Boolean);}
  get defaultSpecies(){const names=this.speciesNames(this.data.qualifying_species);return names.length===1?names[0]:"";}
  get speciesOptions(){
    const names=[...(this.data.manager_fish_species||[]),this.data.qualifying_species,...(this.data.awards||[]).map(a=>a.species),...(this.data.gifts||[]).map(g=>g.species)].flatMap(v=>this.speciesNames(v));
    return [...new Map(names.map(n=>[n.normalize("NFC").toLocaleLowerCase("vi-VN"),n])).values()];
  }
  @tracked repairMessage="";
  get canRequalify(){return this.showManage&&(this.isRunning||this.isSettling);}
  @tracked reviewId=null;
  @tracked reviewReason="";
  @tracked reviewTarget="invalid";
  get reviewDisabled(){return this.busy||this.reviewReason.trim().length<3;}
  get reviewTitle(){return this.reviewTarget==="invalid"?"Không tính giải":"Tính giải lại";}
  @action changeReviewReason(e){this.reviewReason=e.target.value;}
  @action cancelReview(){this.reviewId=null;this.reviewReason="";}
  @tracked reviewDraftState="automatic";
  @tracked reviewDraftReason="";
  get reviewReasonNeeded(){return this.reviewDraftState!=="automatic";}
  @action setReviewState(e){this.reviewDraftState=e.target.value;}
  @action setReviewReason(e){this.reviewDraftReason=e.target.value;}
  @action toggleReview(row){if(this.reviewId===row.id){this.cancelReview();return;}this.reviewId=row.id;this.reviewReason="";this.reviewTarget=row.review_status==="invalid"?"automatic":"invalid";}
  @action saveReview(id,event){
    event.preventDefault();
    if(this.reviewDisabled)return;
    const data={review_status:this.reviewTarget,reason:this.reviewReason.trim()};
    this.perform(async()=>{await ajax("/giai-dau/"+this.data.id+"/weighings/"+id+"/review.json",{type:"POST",data});this.cancelReview();});
  }
  @action handover(award){
    const note=window.prompt("Ghi chú trao giải (tùy chọn)",award.delivery_note||"");
    if(note===null)return;
    let reason="";
    if(award.delivered){reason=window.prompt("Lý do chỉnh sửa ghi nhận trao giải:")||"";if(reason.trim().length<3)return;}
    if(!window.confirm("Xác nhận trao đúng phần thưởng cho ô/ca đã công bố?"))return;
    this.perform(()=>ajax("/giai-dau/"+this.data.id+"/award-delivery.json",{type:"POST",data:{award_key:award.key,delivery_token:award.delivery_token,operation:"confirm",note,reason}}));
  }
  @action cancelHandover(award){
    const reason=window.prompt("Lý do hủy xác nhận trao giải cũ (không tự chuyển sang người mới):");
    if(!reason||reason.trim().length<3)return;
    this.perform(()=>ajax("/giai-dau/"+this.data.id+"/award-delivery.json",{type:"POST",data:{award_key:award.key,delivery_token:award.delivery_cancel_token,operation:"cancel",reason}}));
  }
  @action requalify(){
    if(!this.canRequalify||!window.confirm("Xét lại toàn bộ lượt cá của chương trình theo điều kiện hiện tại? Xếp hạng và quà chưa trao có thể thay đổi; quà đã trao và dữ liệu cá vẫn được giữ."))return;
    this.repairMessage="";
    this.perform(async()=>{const result=await ajax(`/giai-dau/${this.data.id}/requalify.json`,{type:"POST",data:{confirm:"true"}});this.repairMessage=`Đã xét lại điều kiện: ${result.affected||0} lượt cá thay đổi trạng thái.`;});
  }
  journalStatus(r){
    if(r.voided)return {statusText:"Đã hủy: "+(r.void_reason||""),statusTone:"invalid"};
    if(!this.data.competition||(!this.showManage&&!this.display.ranking&&!this.display.awards))return {statusText:"✓ Đã ghi nhận",statusTone:"verified"};
    if(r.qualified)return {statusText:"✓ Đủ điều kiện chung",statusTone:"verified"};
    if(/chờ cân|chưa cân/i.test(r.qualification_note||""))return {statusText:"Chờ cân để xét điều kiện",statusTone:"pending"};
    if(/chờ xác định loại cá/i.test(r.qualification_note||""))return {statusText:"Chờ xác định loại cá",statusTone:"pending"};
    return {statusText:r.qualification_note||"Không đạt điều kiện chung",statusTone:"neutral"};
  }
  get speciesIsCustom(){return this.weighSpeciesCustom||!!this.weighSpecies&&!this.speciesOptions.includes(this.weighSpecies);}
  get reportSpeciesChoice(){return this.speciesIsCustom?"__custom__":this.weighSpecies;}
  @action chooseReportSpecies(e){const v=e.target.value;if(v==="__custom__"){if(!this.speciesIsCustom)this.weighSpecies="";this.weighSpeciesCustom=true;}else{this.weighSpeciesCustom=false;this.weighSpecies=v;}}
  get showSpecies(){return Boolean(this.data.qualifying_species||(this.data.awards||[]).some(a=>a.species)||(this.data.gifts||[]).some(g=>g.species));}
  get showWeighWeight(){return !this.countOnly&&(!this.canBatch||Number(this.weighQuantity||1)===1);}
  get weightUnitGrams(){return this.weighUnit==="g";}
  get weighMin(){return this.weightUnitGrams?1:0.001;}
  get weighMax(){return this.weightUnitGrams?1000000:1000;}
  get weighStep(){return this.weightUnitGrams?1:0.001;}
  get lateWeigh(){const cutoff=Date.parse(this.data.catch_cutoff_iso||this.data.ends_at_iso);return ((this.weighWhen?Date.parse(this.weighWhen+"+07:00"):this.now+this.offset)>cutoff);}
  get showWeighTime(){return this.weighTime;}
  get confirmationRequired(){return this.lateReport||this.isSettling||this.lateWeigh||this.now+this.offset>=Date.parse(this.data.catch_cutoff_iso||this.data.ends_at_iso);}
  get reportSaveLabel(){return this.confirmationRequired?(this.lateConfirmed?"🏆 Lưu cá tính giải":"🐟 Lưu cá không tính giải"):"✓ Xác nhận báo cá";}
  get giftWindows(){return (this.data.gifts||[]).map(g=>({...g,selected:String(g.id)===this.catchGift}));}
  @action chooseCatchGift(e){this.catchGift=e.target.value;}
  @action confirmLate(e){this.lateConfirmed=e.target.checked;if(!this.lateConfirmed)this.catchGift="";}
  @action setWeighField(field,e){this[field]=e.target.value;}
  get weighWhenLabel(){return (this.weighWhen||this.localDate(this.now+this.offset)).replace("T"," · ").replace(/^(\d{4})-(\d{2})-(\d{2})/,"$3/$2");}

  @action toggleWeighTime(){this.weighTime=!this.weighTime;}
  @action setWeighWhen(e){this.weighWhen=e.target.value;}
  @action setQuantity(e){this.weighQuantity=e.target.value;}
  @action setUnit(e){const form=e.target.closest("form"),input=form?.elements.namedItem("weight_kg");const old=this.weighUnit;this.weighUnit=e.target.value;if(input?.value&&old!==this.weighUnit){const v=Number(input.value);input.value=String(Math.round(v*(this.weightUnitGrams?1000:0.001)*1000)/1000);this.weighWeight=input.value;}}
  @action reportAgain(){const n=this.weighSuccess?.seat;this.weighSuccess=null;this.openWeigh(n);}
  @action closeSuccess(){this.weighSuccess=null;if(this.args.onlyWeigh){this.args.onWeighClose?.();return;}this.activeSeat=null;if(this.showManage)this.ownerPanelChoice="seats";this.refresh(true);requestAnimationFrame(()=>document.getElementById("sorae-seat-section")?.scrollIntoView({block:"start"}));}
  get categoryRankings(){return (this.data.category_rankings||[]).map(g=>({...g,title:g.title?("Xếp hạng "+g.title):(g.kind==="smallest"?"Xếp hạng cá nhỏ nhất":"Xếp hạng cá lớn nhất"),rows:g.rows.map(r=>this.decorate(r))}));}
  get multiRanking(){return this.categoryRankings.length>1;}
  @tracked rankViews={};
  rankView(key,rows){
    const source=rows||[], state=this.rankViews[key]||{}, limit=state.limit||(this.showManage?3:5);
    return {key,rows:(state.all?source:source.slice(0,limit)).map(rankDisplayRow),total:source.length,more:source.length>limit,all:Boolean(state.all),collapsed:Boolean(state.collapsed),selected:{["v"+limit]:true}};
  }
  @action changeRankLimit(key,e){
    const limit=Number(e.target.value);
    if(![3,5,10].includes(limit))return;
    this.rankViews={...this.rankViews,[key]:{...this.rankViews[key],limit,all:false}};
  }
  @action toggleRankAll(key){const state=this.rankViews[key]||{};this.rankViews={...this.rankViews,[key]:{...state,all:!state.all}};}
  @action toggleRank(key){const state=this.rankViews[key]||{};this.rankViews={...this.rankViews,[key]:{...state,collapsed:!state.collapsed}};}
  get countRankView(){return this.rankView("count",this.countRanking);}
  get weightRankView(){return this.rankView("weight",this.ranking);}
  get categoryRankViews(){const rows=this.categoryRankings.map(g=>({...this.rankView("category-"+(g.key||g.kind),g.rows),title:g.title}));return this.showManage?rows:rows.filter(g=>g.key===this.publicRankKey);}

  get tvCategoryRankings(){return this.categoryRankings.map(g=>({...g,rows:this.tvExpanded?g.rows:g.rows.slice(0,3)}));}
  @tracked historyLimit=10;
  @action openCompetitionLocks(){if(this.showManage)this.ownerPanelChoice="prepare";requestAnimationFrame(()=>{const button=document.getElementById("sorae-competition-lock-tab");if(button){button.click();button.scrollIntoView({block:"start",behavior:"smooth"});}});}
  @tracked historyPage=1;
  @tracked historySeat="";
  @tracked historyStatus="";
  @tracked historyCollapsed=false;
  @tracked bulkExpanded=false;
  @action toggleJournal(){this.historyCollapsed=!this.historyCollapsed;}
  @action toggleBulk(){this.bulkExpanded=!this.bulkExpanded;}
  @action changeJournal(field,e){
    const value=e.target.value;
    if(field==="historyLimit"){const n=Number(value);if(![5,10,20].includes(n))return;this.historyLimit=n;}
    else if(field==="historySeat"){this.historySeat=value;}
    else if(field==="historyStatus"&&["","weighed","unweighed","voided"].includes(value)){this.historyStatus=value;}
    else return;
    this.historyPage=1;
  }
  @action pageJournal(delta){this.historyPage=Math.max(1,Math.min(this.historyPages,this.currentHistoryPage+delta));}
  get journalLimitSelected(){return {["v"+this.historyLimit]:true};}
  get journalStatusSelected(){return {[this.historyStatus||"all"]:true};}
  get journalAllSeats(){return !this.historySeat;}
  get journalSeats(){return [...new Set(this.history.map(r=>r.seat).filter(n=>n!=null))].sort((a,b)=>a-b).map(n=>({n,selected:String(n)===this.historySeat}));}
  get journalWeighed(){return this.history.filter(r=>!r.voided&&r.has_weight).length;}
  get journalUnweighed(){return this.history.filter(r=>!r.voided&&!r.has_weight).length;}
  get journalVoided(){return this.history.filter(r=>r.voided).length;}
  get filteredHistory(){return this.history.filter(r=>(!this.historySeat||String(r.seat)===this.historySeat)&&(!this.historyStatus||(this.historyStatus==="voided"?r.voided:!r.voided&&(this.historyStatus==="weighed"?r.has_weight:!r.has_weight))));}
  get historyPages(){return Math.max(1,Math.ceil(this.filteredHistory.length/this.historyLimit));}
  get currentHistoryPage(){return Math.min(this.historyPage,this.historyPages);}
  get journalPrev(){return this.currentHistoryPage>1;}
  get journalNext(){return this.currentHistoryPage<this.historyPages;}
  get displayHistory(){return this.filteredHistory.slice((this.currentHistoryPage-1)*this.historyLimit,this.currentHistoryPage*this.historyLimit).map(r=>({...r,displaySpecies:r.species==="Chưa ghi loại cá"?"":r.species}));}
  get bulkPreview(){return this.bulkExpanded?this.bulkHistory:this.bulkHistory.slice(0,3);}
  get moreBulk(){return this.bulkHistory.length>3;}
  inFlight = false;
  @tracked activeAwardKey = null;
  @tracked correction = null;
  @tracked correctionPhoto = "";
  @tracked correctionPhotoBusy = false;
  @tracked correctionPhotoError = "";
  correctionPhotoSequence = 0;
  get correctionBusy(){return this.busy||this.correctionPhotoBusy||Boolean(this.correctionPhotoError);}
  @action clearCorrectionPhoto(){
    this.correctionPhotoSequence++;
    this.correctionPhoto="";this.correctionPhotoBusy=false;this.correctionPhotoError="";
    for(const id of ["sorae-correction-camera","sorae-correction-library"]){
      const input=document.getElementById(id);if(input)input.value="";
    }
  }
  @action async chooseCorrectionPhoto(event){
    const file=event.target.files?.[0];if(!file||this.busy)return;
    this.clearCorrectionPhoto();
    const seq=++this.correctionPhotoSequence;
    this.correctionPhotoBusy=true;
    try{
      const result=await compressPhoto(file);
      if(seq===this.correctionPhotoSequence&&!this.isDestroying&&!this.isDestroyed)this.correctionPhoto=result.data;
    }catch(error){
      if(seq===this.correctionPhotoSequence)this.correctionPhotoError=error.message||"Không xử lý được ảnh.";
    }finally{
      if(seq===this.correctionPhotoSequence)this.correctionPhotoBusy=false;
    }
  }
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
  @tracked tvExpanded = false;
  @tracked tvToolsIdle=false;
  @action tvWake(){if(!this.tv)return;this.tvToolsIdle=false;clearTimeout(this.tvIdleTimer);this.tvIdleTimer=setTimeout(()=>{if(!this.isDestroying)this.tvToolsIdle=true;},5000);}

  @action toggleTVExpanded(){this.tvExpanded=!this.tvExpanded;}
  @action changeTVTheme(event) { this.tvTheme = event.target.value; }
  get draftScope(){return scopeFor(this,this.data.id);}
  get activeSeatKey(){return "seat-"+this.activeSeat+"-"+(this.sessionMode||"session");}
  get receiveKey(){return (this.receiveSupplement?"supplement-":"receive-")+this.activeSeat;}
  get reserveKey(){return "reserve-"+this.activeSeat;}
  get moveKey(){return "move-"+this.activeSeat;}
  get correctionKey(){return "correction-"+this.correction?.id;}
  get warningCount(){return this.alertSeats.filter(s=>s.session_state==="urgent"||s.session_state==="soon").length;}
  get expiredCount(){return this.alertSeats.filter(s=>s.expired).length;}
  get closedEvent(){return this.isFinished || this.data.status==="cancelled" || this.isSettling;}
  get mainSeatLabel(){return this.closedEvent?"Suất đã đặt":this.isOpen?"Đã nhận ô":"Đang câu";}
  get mainSeatCount(){return this.closedEvent?this.data.manual_count:this.data.occupied_count;}
  get tvAwards(){return this.awards.map(a=>({...a,prize:prizeText(a.prize),weighClock:formatTime(a.result?.weight_grams == null && a.result?.caught_at ? a.result.caught_at : a.result?.weighed_at)}));}
  get tvRanking(){return this.tvExpanded?this.ranking:this.ranking.slice(0,3);}
  get tvCountRanking(){return this.tvExpanded?this.countRanking:this.countRanking.slice(0,3);}
  get tvRecent(){return this.tvExpanded?this.history:this.history.slice(0,6);}
  get tvGifts(){return (this.tvExpanded?(this.data.gifts||[]):(this.data.gifts||[]).slice(0,2)).map(g=>({...g,limited:g.stock!==null&&g.stock!==undefined,paused:g.status==="Tạm dừng"}));}
  get tvMoreGifts(){return Math.max(0,(this.data.gifts||[]).length-this.tvGifts.length);}
  get tvSpontaneous(){return (this.data.spontaneous_gifts||[]).filter(g=>!g.cancelled).slice(-1);}
  get tvHasGift(){return this.tvGifts.length||this.tvSpontaneous.length;}
  get tvHasResults(){return this.showRanking||this.showHistory;}
  get tvRankingHeading(){return this.showMost?"Xếp hạng & số cá":"Xếp hạng";}
  // Display density only: ranking, awards, eligibility and the API are unchanged.
  get tvAwardDensity(){const n=this.tvAwards.length;return n<=4?String(Math.max(1,n)):n%4===0?"4":n%3===0?"3":n===5?"3":"4";}
  get tvEmpty(){return !(this.showHistory&&this.history.length)&&!(this.showRanking&&(this.ranking.length||this.countRanking.length||this.categoryRankings.some(g=>g.rows.length)));}
  get tvRankDensity(){
    const n=(this.data?.category_rankings?.length>1?this.tvCategoryRankings.reduce((sum,g)=>sum+g.rows.length,0):this.tvRanking.length)+(this.showMost?this.tvCountRanking.length:0);
    return n>4?"compact":n>2?"normal":n===1?"single":"large";
  }
  get tvRecentDensity(){return this.tvRecent.length>2?"normal":this.tvRecent.length===1?"single":"large";}
  get tvClockDensity(){return /^\d{2}:\d{2}:\d{2}$/.test(this.timer)?"large":"compact";}

  get tvExit(){const u=new URL(window.location.href);u.searchParams.delete("tv");return u.pathname+u.search;}
  get seatStartLabel(){return (this.currentSeat?.session_starts_at||"").replace("T"," · ").replace(/^(\d{4})-(\d{2})-(\d{2})/,"$3/$2/$1");}
  get seatEndLabel(){return (this.currentSeat?.session_ends_at||"").replace("T"," · ").replace(/^(\d{4})-(\d{2})-(\d{2})/,"$3/$2/$1");}
  get hasOpenEditor(){return this.showManage && (this.showWeigh||this.weighSuccess||this.activeAwardKey||this.mostCriteriaKey||this.correction||this.reviewId||this.activeSeat||visibleEditor(document.querySelector(".sorae-mode-panel:not([hidden])")));}
  get manualTimeEditorOpen(){
    return Boolean(this.activeAwardKey && (this.data.awards||[]).some(a=>a.key===this.activeAwardKey&&a.manual&&["first","last"].includes(a.kind)));
  }
  canApplyRefresh(force){return !(this.showManage && (this.mostCriteriaKey || this.activeAwardKey || (force?visibleEditor(document.querySelector(".sorae-mode-panel:not([hidden])"),true):this.hasOpenEditor)));}
  @action refreshPrivacy(){return this.refresh(true);}
  @tracked showReservation = false;
  @tracked receiveOpen = false;
  @tracked moveOpen = false;
  @tracked seatHistoryOpen = false;
  @tracked uploadProgress = null;
  @tracked uploadFailed = false;
  weighOptions = [];
  @tracked weighKey = null;
  get finalWeightSeat(){return {number:Number(this.args.initialSeat)};}
  get countOnly(){return this.data.recording_mode==="count";}
  get weightRequired(){return !this.countOnly && this.data.recording_mode!=="flexible";}
  get canBatch(){return !this.weightRequired;}
  get showWeightRanking(){const categories=this.data.award_categories;return this.showRanking && this.data.competition && !this.countOnly && (!categories?.length || categories.some(a=>["biggest","smallest","nearest","total"].includes(a.kind)));}
  get showTotalWeight(){return this.display.total_weight && !this.countOnly;}
  get display() { return this.data.display || {}; }
  get hasPrizes(){return Boolean(this.data.prizes||this.data.prizes_html);}
  get showAwards() { return this.data.competition && this.display.awards; }
  get showRanking() { return this.display.ranking && (this.data.competition || this.data.show_most); }
  get showSeatSection(){return this.showSeats&&this.showLegacyOperations;}
  get showSeats() { return this.display.seats; }
  get showHistory() { return this.display.history && (this.showManage || this.tv || this.isRunning || this.isSettling || Boolean(this.data.history?.length || this.data.bulk_weights?.length)); }
  @tracked rosterQuery="";
  get showRoster(){return !this.showManage&&Boolean(this.data.public_competition_entries?.length);}
  get roster(){const q=this.rosterQuery.trim().toLowerCase();return (this.data.public_competition_entries||[]).filter(r=>[r.entry_number,r.name,r.seat].some(v=>String(v??"").toLowerCase().includes(q)));}
  @action searchRoster(e){this.rosterQuery=e.target.value;}
  get canShare() { return Boolean(this.data.share_path); }
  get sharePath() { return this.data.share_path; }
  get visibleSeats() {
    const seats=this.seats, mode=this.seatMode;
    const rawRanks = new Map(seats.filter(s=>s.count>0).sort((a,b)=>b.count-a.count||a.number-b.number).map((s,i)=>[s.number,i+1]));
    return seats.map(s=>{
      const maxGrams=this.display.ranking&&this.data.competition&&Object.prototype.hasOwnProperty.call(s,"biggest_rank_grams")?s.biggest_rank_grams:s.seat_max_weight_grams;
      const minGrams=this.display.ranking&&this.data.competition&&Object.prototype.hasOwnProperty.call(s,"smallest_rank_grams")?s.smallest_rank_grams:s.seat_min_weight_grams;
      const metrics={seat:this.display.fish_count&&s.count?s.count+" cá":"",fish:s.count?s.count+" cá":"",max:maxGrams!=null?formatKg(maxGrams):"",min:minGrams!=null?formatKg(minGrams):"",gift:s.delivered_gifts?s.delivered_gifts+" 🎁":"",time:s.session_label||""};
      const rank = !this.display.ranking ? null : mode==="fish" ? rawRanks.get(s.number) : mode==="most" ? s.count_rank : mode==="max" ? s.biggest_rank : mode==="min" ? s.smallest_rank : null;
      const rankBadge = rank ? rankText(rank) : "";
      if(mode==="most")metrics.most=s.score!=null?s.score+" điểm":s.eligible_fish_count ? s.eligible_fish_count+" cá" : (s.count ? "0 tính giải" : "");
      const awardLabels=this.showAwards?(this.data.awards||[]).filter(a=>Number(a.result?.seat)===s.number).map(a=>({key:a.key,title:a.title+((s.historical_award_keys||[]).includes(a.key)?" (lượt trước)":""),status:a.needs_reconfirm?"Cần xác nhận lại":a.manual||a.confirmed?"Đã xác nhận":this.isFinished?"Chung cuộc":"Tạm thời",icon:"🏆"})):[];
      metrics.award=awardLabels.length?awardLabels.length+" giải":"";
      const fishSummary=(s.fish_summary||[]).map(r=>({species:r.species||"Chưa ghi loại",label:[r.count!=null?r.count+" con":"",r.grams!=null?formatKg(r.grams):"",r.unweighed>0?r.unweighed+" chưa cân":""].filter(Boolean).join(" · ")}));
      return {...s,rank,rankBadge,maxGrams,minGrams,awardLabels,hasAward:awardLabels.length>0,fishSummary,displayName:s.public_angler||(this.showManage?s.angler_label:""),countLabel:this.display.fish_count&&s.count!=null?s.count+" con":"",secondaryCount:mode==="fish"&&this.display.ranking&&this.showMost&&s.count&&s.eligible_fish_count!=null&&s.eligible_fish_count!==s.count?s.eligible_fish_count+" tính giải":!["seat","fish"].includes(mode)&&this.display.fish_count&&s.count!=null?s.count+" con":"",metric:metrics[mode]||"",aria_label:"Ô "+s.number+(this.display.booked?", "+(s.expired?"quá giờ":s.occupied?"đang câu":s.reserved?"đã đặt":s.supplemented?"đã bổ sung":"trống"):"")+(rank?", hạng "+rank:"")+(metrics[mode]?", "+metrics[mode]:""),tileState:s.excluded?"excluded":!this.display.booked?"neutral":s.expired?"late":s.occupied?"active":s.supplemented?"supplemented":s.reserved?"reserved":"empty"};
    });
  }
  @action toggleReceive() {
    this.backSeatEditor();
    this.seatDraft={...this.seatDraft,receiveName:(this.currentSeat?.reservation_name||"").slice(0,50)};
    this.defaultSession();this.startEdit=false;this.endEdit=false;
    this.receiveSupplement=this.lateSeatReceive;
    this.supplementConfirmed=false;
    if(this.receiveSupplement){this.sessionStart="";this.sessionEnd="";this.startEdit=false;this.endEdit=false;}
    this.receiveOpen=true;
  }
  @action toggleMove() { this.backSeatEditor();this.moveOpen=true; }
  @action toggleSeatHistory() { this.seatHistoryOpen=!this.seatHistoryOpen;this.seatHistoryExpanded=false; }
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
    if(this.args.initialSeat && this.args.initialSeat<=this.data.capacity){this.activeSeat=this.args.initialSeat;this.ownerPanelChoice="seats";}
    this.draftCount = this.data.manual_count;
    this.offset = Date.parse(this.data.server_now) - Date.now();
    this.lastId = this.data.latest_id || 0;
    this.poll = setInterval(() => {if(!this.args.paused&&!document.hidden)this.refresh();}, this.tv?20000:60000);
    this.clock = setInterval(() => { this.now = Date.now(); if(!this.args.paused&&!this.args.onlyWeigh)this.checkSessionAlerts(); }, 1000);
    if(this.tv)this.tvWake();
    if(this.args.onlyWeigh&&!this.args.finalWeight)this.openWeigh(this.args.initialSeat);
  }

  willDestroy() {
    super.willDestroy();
    clearInterval(this.poll);
    clearInterval(this.clock);clearTimeout(this.tvIdleTimer);
    this.sequence++;
    this.photoSequence++;
    this.context?.close()?.catch(() => {});
  }

  get seatReportPath() { return this.reportPath + "?kind=seats"; }
  get bulkReportPath() { return this.reportPath + "?kind=bulk_weights"; }
  get giftReportPath() { return this.reportPath + "?kind=gifts"; }
  get reportPath() { return `/giai-dau/${this.data.id}/report.csv`; }
  get tv() { return this.args.tv; }
  get managerSeatPath(){return "/quan-ly-ho-cau?pond_id="+encodeURIComponent(this.args.managerPondId||"")+"&seat="+encodeURIComponent(this.activeSeat||1)+"&program_id="+encodeURIComponent(this.data.id);}
  get selectedSeatCompetition(){const s=this.visibleSeats.find(s=>s.number===this.activeSeat);return s?{...s,awardLabels:s.awardLabels.filter(a=>!(s.historical_award_keys||[]).includes(a.key))}:s;}
  get managerProgramInfo(){const {id,title,mode,status,capacity,ends_at_iso,excluded_seats}=this.data;return {id,title,mode,status,capacity,ends_at_iso,excluded_seats};}
  get sharedManagerSeat(){return !this.currentSeat?.excluded&&this.showManage&&this.args.managerPondId&&(this.managerUsesSeats||(!this.currentSeat?.occupied&&!this.currentSeat?.reserved))?(globalThis[Symbol.for("vn.sorae.component.sorae-manager-seat-shared")]||getOwner(this).factoryFor("component:sorae-manager-seat-shared")?.class):null;}
  @action sharedChanged(seat){this.activeSeat=Number(seat);requestAnimationFrame(()=>this.refresh(true));}
  @action sharedHistory(){this.seatHistoryOpen=!this.seatHistoryOpen;this.refresh(true);}
  get managerUsesSeats(){return this.data.manager_managed||this.currentSeat?.manager_linked;}
  get detailLink() { return this.data.public_path || `/giai-dau?id=${this.data.id}`; }
  get tvLink() { const path=this.sharePath || this.detailLink; return path + (path.includes("?") ? "&" : "?") + "tv=true"; }
  get isOpen() { return this.data.status === "open"; }
  get isRunning() { return this.data.status === "running"; }
  get isFinished() { return this.data.status === "finished"; }
  get isSettling() { return this.data.status === "settling"; }
  get canSeatReport() { return this.canReport; }
  get showSpontaneousGiftSection(){return this.showManage||Boolean(this.data.spontaneous_gifts?.length);}
  get showGiftSection() { return this.showManage || Boolean(this.data.gifts?.length || this.data.spontaneous_gifts?.length); }
  get showGalleryLink() { return this.showManage || Boolean(this.data.award_photos?.length); }
  @action toggleReservation() {
    this.backSeatEditor();
    const seat=this.currentSeat;
    this.seatDraft={...this.seatDraft,reservationName:seat?.reservation_name||"",reservationNote:seat?.reservation_note||""};
    this.reservationDate=seat?.reservation_at||"";this.showReservation=true;
  }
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
  get managerUnified(){return Boolean(this.data.manager_managed && this.args.managerPondId && globalThis[Symbol.for("vn.sorae.manager.unified")]);}
  get showLegacyOperations(){return !this.showManage||!this.managerUnified;}
  get showManage() { return this.data.can_manage && !this.tv && !this.args.preview; }
  get canChangeCount() { return this.showManage && (this.isOpen || this.isRunning); }
  get showBiggest() { return this.data.show_biggest; }
  get showSmallest() { return this.data.show_smallest; }
  get showMost() { return this.data.show_most; }
  get canConfirmAwards() { return this.showManage && (this.isRunning || this.isSettling || this.isFinished); }
  get hasManualAwards() { return (this.data.awards || []).some((a) => a.manual); }
  get canEditMost(){return this.showManage && (this.isOpen || this.isRunning || this.isSettling);}
  @tracked mostCriteriaKey = null;
  @tracked mostDraft = {};
  @action openMost(award) {
    if (this.busy) return;
    this.mostDraft={species_scope:award.species_scope||"common",species:award.species||"",min_kg:award.minKg,reason:""};
    this.mostCriteriaKey=award.key;
    this.error="";
  }
  @action setMost(field,e){this.mostDraft={...this.mostDraft,[field]:e.target.value};}
  @action restoreMost(e){this.mostDraft={...this.mostDraft,...e.detail};}
  @action cancelMost(){if(!this.busy){this.mostCriteriaKey=null;this.error="";this.refresh();}}
  @action saveMostCriteria(key,event){
    event.preventDefault();
    if(!this.canEditMost||!window.confirm("Áp dụng tiêu chí mới và tính lại xếp hạng đầu cá? Kết quả tạm thời có thể thay đổi; không đổi lượt cá hay quà đã trao."))return;
    const form=event.currentTarget, data=Object.fromEntries(new FormData(form));
    this.perform(async()=>{await ajax(`/giai-dau/${this.data.id}/most-criteria.json`,{type:"POST",data:{...data,award_key:key,confirm:"true"}});clearDraft(form);this.mostCriteriaKey=null;});
  }
  get bulkHistory(){return (this.data.bulk_weights||[]).map(g=>({...g,weightLabel:formatKg(g.weight_grams),residualLabel:formatKg(g.residual_grams)}));}
  get awards() {
    return (this.data.awards || []).map((a) => ({
      ...a, awardIcon:({biggest:"🏆",largest:"🏆",smallest:"🐟",most:"🐟",first:"⏱",last:"⏱",total:"⚖"})[a.kind]||"🏅", financePath: this.args.managerPondId&&a.result?.seat&&(a.manual||a.confirmed||this.isFinished)?"/quan-ly-ho-cau?"+new URLSearchParams({pond_id:this.args.managerPondId,tab:"finance",program_id:this.data.id,expense_ref:"award:"+a.key,expense_name:"Thưởng "+a.title+" – ô "+a.result.seat,expense_category:"award"}).toString():null, fresh:this.fresh&&this.freshAwardKeys.includes(a.key), draftKey: (a.kind==="most"?"most-criteria-":"manual-award-")+a.key,
      isCount: a.kind === "most", prizeLabel: prizeText(a.prize),
      scopeAll: a.species_scope === "all", scopeSpecific:a.species_scope==="specific",scopeCommon:!a.species_scope||a.species_scope==="common",
      minKg: a.min_weight_grams==null?"":String(a.min_weight_grams/1000),
      countRule: a.kind==="most" ? ((a.species_scope==="all"?"Mọi loại cá":a.species_scope==="specific"?"Loại cá riêng":"Theo loại cá chung") + (a.min_weight_grams===0?" · Không yêu cầu cân":a.min_weight_grams==null?" · Ngưỡng cân theo chung":" · Từ "+formatKg(a.min_weight_grams))) : "",
      isWeight: (!a.manual && !["most","first","last"].includes(a.kind)) || (a.manual && a.kind === "total"),
      isManualTime: ["first","last"].includes(a.kind),
      statusLabel: a.manual ? (a.result ? "Đã công bố" : "Chờ xác nhận") : (a.needs_reconfirm ? "Cần xác nhận lại" : a.confirmed && a.result ? "Đã xác nhận" : this.isFinished ? "Chung cuộc" : "Tạm thời"),
      canConfirm: this.canConfirmAwards || (this.showManage && this.isRunning && a.manual && ["total","first","last"].includes(a.kind)),
      editingMost: this.mostCriteriaKey===a.key,
      mostScopeAll: this.mostDraft.species_scope==="all", mostScopeCommon: this.mostDraft.species_scope==="common", mostScopeSpecific: this.mostDraft.species_scope==="specific",
      mostError: this.mostCriteriaKey===a.key ? this.error : "",
      isTotal: a.kind === "total", targetLabel: a.target_grams ? formatKg(a.target_grams) : "",
      result: a.result ? { ...a.result, weight_label: a.result.weight_grams == null ? "Chưa cân" : formatKg(a.result.weight_grams), clock: a.result.catch_time_confirmed?"Đã xác nhận đúng giờ":formatTime(a.result.caught_at || a.result.weighed_at),
        confirmed_label: a.result.confirmed_at ? new Date(a.result.confirmed_at).toLocaleString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh" }) : "" } : null,
      activeError: this.activeAwardKey === a.key ? this.error : "",
      editing: this.activeAwardKey === a.key,
    }));
  }
  get countRanking() {
    const rows = (this.data.count_ranking || []).map(r=>({...r,rankLabel:rankText(r.rank),speciesCountLabel:Object.entries(r.species_counts||{}).map(([n,c])=>n+": "+c).join(" · ")}));
    return this.tv ? rows.slice(0, 10) : rows;
  }
  localTime(iso){return new Date(Date.parse(iso)+7*3600000).toISOString().slice(0,16);}
  @action restoreManual(e){
    const fields=e.detail||{};
    const restored={...this.awardDraft,...fields};
    // v0.1.24 drafts stored the entire optional datetime as caught_at.
    if(this.manualTimeEditorOpen && !Object.hasOwn(fields,"award_time_enabled")){
      const legacy=typeof fields.caught_at==="string"?fields.caught_at:"";
      restored.award_time_enabled=Boolean(legacy);
      if(legacy){restored.award_day=legacy.slice(0,10);restored.award_clock=legacy.slice(11,16);}
    }
    this.awardDraft=restored;
  }
  @action openManualAward(key) {
    if(this.busy)return;
    const opening=this.activeAwardKey!==key;
    if(opening){
      const result=(this.data.awards||[]).find(a=>a.key===key)?.result;
      const caught=result?.caught_at?this.localTime(result.caught_at):"";
      this.awardDraft={session_key:result?.session_key||"",fish_count:result?.fish_count==null?"":String(result.fish_count),reason:"",seat:result?.seat==null?"":String(result.seat),recipient:result?.recipient||"",note:result?.note||"",weight_kg:result?.weight_grams==null?"":String(result.weight_grams/1000),caught_at:caught,
        award_time_enabled:Boolean(caught),award_day:caught?caught.slice(0,10):this.currentAwardLocal.slice(0,10),award_clock:caught?caught.slice(11,16):""};
    }
    this.activeAwardKey=opening?key:null;
    this.error = "";
    if(!opening)this.refresh();
  }
  @action closeAwardEditor(){if(this.busy)return;this.activeAwardKey=null;this.error="";this.refresh();}
  @action awardKeydown(e){if(e.key==="Escape"){e.preventDefault();this.closeAwardEditor();}}
  @action selectAwardSeat(number){this.awardDraft={...this.awardDraft,seat:String(number),session_key:""};}
  get awardSeatChoices(){const byNumber=new Map(this.seats.map(s=>[Number(s.number),s]));return Array.from({length:Number(this.data.capacity)||0},(_,i)=>{const n=i+1;const seat=byNumber.get(n);return {n,selected:String(n)===String(this.awardDraft.seat),label:seat?.option_label||"Ô "+n};});}
  get awardSessionChoices(){return (this.data.award_session_choices?.[this.awardDraft.seat]||[]).map(r=>({...r,selected:r.key===this.awardDraft.session_key}));}
  get selectedAwardSeat(){return this.awardSeatChoices.find(s=>s.selected)?.label||"Chưa chọn ô";}
  manualAwardPayload(award, fields){
    if(!award.isManualTime)return {...fields,award_key:award.key};
    // Keep old public recipient only for the same seat; new first/last awards
    // no longer require a name. Time is optional and never invented.
    const payload={award_key:award.key,seat:fields.seat,session_key:fields.session_key,note:fields.note||"",recipient:String(award.result?.seat)===String(fields.seat)?award.result?.recipient||"":"",caught_at:""};
    if(fields.award_time_enabled==="true"){
      const day=fields.award_day||"",clock=fields.award_clock||"";
      if(!/^\d{4}-\d{2}-\d{2}$/.test(day)||!/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(clock)){
        throw new Error("Chọn ngày và nhập giờ 24h hợp lệ, ví dụ 06:15 hoặc 18:30.");
      }
      payload.caught_at=day+"T"+clock;
    }
    return payload;
  }
  @action confirmManualAward(key, event) {
    event.preventDefault();
    if(this.busy)return;
    const draftElement=event.currentTarget;
    const award=this.awards.find(a=>a.key===key);
    if(!award?.canConfirm)return;
    let payload;
    try { payload=this.manualAwardPayload(award,Object.fromEntries(new FormData(draftElement))); }
    catch(e){this.error=e.message;return;}
    // The explicitly labelled publish button is sufficient for first/last.
    // Keep the existing confirmation for the other manual categories.
    if(!award.isManualTime&&!window.confirm(award.result?"Lưu kết quả đã chỉnh sửa? Nếu đã ghi chi hoặc cấn trừ thưởng, hãy kiểm tra lại đối soát.":"Xác nhận công bố ô nhận hạng mục này?"))return;
    this.perform(async () => {
      await ajax(`/giai-dau/${this.data.id}/manual-award.json`, { type: "POST", data: payload });
      clearDraft(draftElement); this.activeAwardKey = null;
    });
  }
  @action confirmAutomatic(award) {
    if(this.busy||!award.canConfirm||!award.has_candidate)return;
    if(!window.confirm("Xác nhận kết quả theo bảng xếp hạng tự động hiện tại? Nếu đã ghi chi hoặc cấn trừ thưởng, hãy kiểm tra lại đối soát."))return;
    this.perform(async()=>{await ajax(`/giai-dau/${this.data.id}/manual-award.json`,{type:"POST",data:{award_key:award.key,candidate_token:award.candidate_token,operation:"confirm"}});this.activeAwardKey=null;});
  }
  @action saveAutomatic(key,event) {
    event.preventDefault();
    if(this.busy)return;
    const form=event.currentTarget, award=this.awards.find(a=>a.key===key);
    if(!award?.canConfirm)return;
    let data;
    try{data={...Object.fromEntries(new FormData(form)),award_key:key};}catch(e){this.error=e.message;return;}
    data.reason=form.elements.namedItem("reason")?.value||"";
    if(!window.confirm("Công bố kết quả điều chỉnh? Nếu đã ghi chi hoặc cấn trừ thưởng, hãy kiểm tra lại đối soát."))return;
    this.perform(async()=>{await ajax(`/giai-dau/${this.data.id}/manual-award.json`,{type:"POST",data:{...data,award_key:key,candidate_token:award.candidate_token,operation:"override"}});clearDraft(form);this.activeAwardKey=null;});
  }
  @action removeManualAward(key) {
    if (!this.awards.find(a=>a.key===key)?.canConfirm || !window.confirm("Gỡ kết quả của hạng mục này? Nếu đã ghi chi hoặc cấn trừ thưởng, cần kiểm tra lại đối soát.")) { return; }
    this.activeAwardKey = key;
    this.perform(async () => {
      await ajax(`/giai-dau/${this.data.id}/manual-award.json`, { type: "POST", data: { award_key: key, remove: "true" } });
      this.activeAwardKey = null;
    });
  }
  get ranking() {
    const groups = this.data.category_rankings || [];
    const rows = (!this.tv&&groups.length===1?groups[0].rows:(this.data.ranking || [])).map((r) => this.decorate(r));
    return this.tv ? rows.slice(0, 10) : rows;
  }
  get history() {
    const rows = (this.data.history || []).map((r) => ({
      ...this.decorate(r),
      ...this.journalStatus(r),
      reviewOpen:this.reviewId===r.id, reviewLabel:r.review_status==="invalid"?"Tính giải lại":"Không tính giải", canReview:this.showManage&&this.data.competition&&(this.isRunning||this.isSettling)&&!r.voided,
      can_correct: this.showManage && (this.isRunning || this.isSettling || this.isFinished) && !r.voided,
      can_void: this.showManage && (this.isRunning || this.isSettling || this.isFinished) && !r.voided && !r.in_bulk_weight,
      canAddWeight: this.showManage && !this.countOnly && !r.voided && r.weight_grams==null,
      countStatus: typeof r.count_eligible==="boolean" ? (r.count_eligible?"✓ Đủ điều kiện tính đầu cá":r.count_reason||"Không đủ điều kiện tính đầu cá") : "",
      countTone:r.count_eligible?"verified":"pending",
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
      delivered_gifts: s.delivered_gifts || 0,
      rank_badge: medals[s.top_rank] || "",
      latest: s.number === this.data.latest_seat,
      has_gift: (this.data.spontaneous_gifts || []).some(g=>g.seat===s.number&&!g.cancelled) || (this.data.gifts||[]).some(g=>(g.grants||[]).some(r=>r.seat===s.number&&!r.revoked)),
      selected: s.number === this.activeSeat,
      selected_for_weigh: s.number === this.draftSeat,
      option_label: `Ô ${s.number}${(s.public_angler||s.angler_label) ? " · " + (s.public_angler||s.angler_label) : ""}`,
      photo_label: `Xem ảnh đối chứng ô ${s.number}`,
      aria_label: `Ô ${s.number}${this.display.booked ? ", "+(s.occupied ? "có người ngồi" : s.supplemented ? "đã bổ sung" : s.reserved ? "đã đặt trước" : "trống") : ""}${this.display.fish_count ? ", "+s.count+" con" : ""}${s.top_rank ? ", hạng " + s.top_rank : ""}${s.min_weight_grams != null ? ", cá nhỏ nhất" : ""}`,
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
    const elapsed = left<=0?Math.floor(-left/60000):minutes;
    const parts = [];
    if(elapsed>=1440)parts.push(Math.floor(elapsed/1440)+" ngày");
    if(elapsed%1440>=60)parts.push(Math.floor(elapsed%1440/60)+" giờ");
    if(elapsed%60||!parts.length)parts.push(elapsed%60+" phút");
    const label=left<=0?(elapsed===0?"Vừa hết ca":"Quá giờ "+parts.join(" ")):"Còn "+parts.join(" ");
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
    this.durationHours=5;this.durationInput="5";this.sessionStart = this.localDate(startMs);
    this.sessionEnd = this.localDate(startMs + 5 * 3600000);
  }
  @action setSessionStart(e) { this.sessionStart = e.target.value; if(!this.endEdit)this.quickHours(this.durationHours); }
  @action setSessionEnd(e) { this.sessionEnd = e.target.value; this.endEdit=true; }
  @action quickHours(hours) {
    const base = this.sessionExtending ? this.currentSeat?.session_ends_at : this.sessionStart;
    const ms = Date.parse(base + "+07:00");
    if (Number.isFinite(ms)) { this.durationHours=hours;this.durationInput=String(hours);this.sessionEnd = this.localDate(ms + hours * 3600000); }
  }
  @action openSession(mode) {
    if (!this.currentSeat?.occupied) { return; }
    this.backSeatEditor();
    this.seatDraft={...this.seatDraft,sessionName:this.currentSeat.angler_label||""};
    this.durationHours=5;this.durationInput="5";
    this.startEdit=true;this.endEdit=true;this.sessionMode = mode;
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
    if(this.showManage)this.ownerPanelChoice="seats";
    this.activeSeat = n;
    this.sessionMode = "";
    this.showReservation = false;
    this.receiveOpen=false;this.moveOpen=false;this.seatHistoryOpen=false;this.seatHistoryExpanded=false;
    this.refresh(true);
  }
  @action async refreshMedia() { await new Promise(resolve=>requestAnimationFrame(resolve));return this.refresh(true); }

  get currentSeat() { return this.seats.find((s) => s.number === this.activeSeat); }
  get occupiedSeats() { return this.seats.filter((s) => s.occupied); }
  // Vacancy does not depend on the clock. Keep the option list stable while typing.
  get vacantSeats() { return (this.data.seats||[]).filter((s) => !s.excluded && !s.occupied && !s.reserved); }
  get nonOccupiedSeats() { return this.seats.filter((s) => !s.occupied); }
  get canManageSeats() { return !this.currentSeat?.excluded && !this.data.manager_managed && !this.currentSeat?.manager_linked && this.showManage && (this.isOpen || this.isRunning); }
  get lateSeatReceive(){return this.isSettling || (this.isRunning && this.now + this.offset >= Date.parse(this.data.catch_cutoff_iso||this.data.ends_at_iso));}
  get canReceiveSeat(){return !this.currentSeat?.excluded && (!this.data.manager_managed || this.lateSeatReceive) && !this.currentSeat?.manager_linked && this.showManage && (this.isOpen||this.isRunning||this.isSettling);}
  get quickSeat(){return this.seats.find(s=>s.number===this.draftSeat);}
  get canSupplementCurrentSeat(){return this.canReceiveSeat && !this.currentSeat?.occupied && !(this.lateSeatReceive&&this.currentSeat?.supplemented);}
  get hasSupplementedSeats(){return this.seats.some(s=>s.supplemented);}
  get canQuickReceive(){return (!this.data.manager_managed || this.lateReport) && this.canReport && this.quickSeat && !this.quickSeat.manager_linked && !this.quickSeat.occupied && !(this.lateReport&&this.quickSeat.supplemented);}
  @action confirmParticipation(e){this.supplementConfirmed=e.target.checked;}
  @action confirmQuickParticipation(e){this.quickSupplementConfirmed=e.target.checked;}
  @action setSupplementStart(e){this.sessionStart=e.target.value;}
  @action restoreSupplement(e){
    this.seatDraft={...this.seatDraft,receiveName:e.detail.angler_label||""};
    this.sessionStart=e.detail.session_starts_at||"";
    this.startEdit=Boolean(this.sessionStart);
    this.supplementConfirmed=e.detail.participation_confirm===true;
  }
  @tracked quickReceive=false;
  @tracked quickStart="";
  @tracked quickEnd="";
  @tracked quickName="";
  @action toggleQuickReceive(){
    this.quickReceive=!this.quickReceive;
    if(this.quickReceive && !this.quickStart && !this.lateReport)this.quickStart=this.localDate(this.now+this.offset);
  }
  @action setQuickField(field,e){this[field]=e.target.value;}
  @action quickReceiveHours(hours){
    const ms=Date.parse(this.quickStart+"+07:00");
    if(Number.isFinite(ms))this.quickEnd=this.localDate(ms+hours*3600000);
  }
  get canReport() { return this.showManage && (this.isRunning || this.isSettling); }
  get weighLocked() { return this.busy || this.uploadFailed; }
  @tracked seatHistoryExpanded=false;
  @action toggleSeatHistoryMore(){this.seatHistoryExpanded=!this.seatHistoryExpanded;}
  get seatHistory() { return this.history.filter(r=>r.seat===this.activeSeat); }
  get seatHistoryPreview(){return this.seatHistoryExpanded?this.seatHistory:this.seatHistory.slice(0,5);}
  get seatHistoryMore(){return this.seatHistory.length>5;}
  get submittingPhoto() { return this.busy || this.photoBusy; }
  get noMoveTargets() { return this.vacantSeats.length === 0; }
  get missingDraftSeat() { return this.draftSeat == null; }
  get seatEvents() {
    const names = { check_in: "Nhận ô", supplement: "Bổ sung ô đã tham gia", move: "Đổi ô", move_reservation: "Đổi ô đặt trước", check_out: "Trả ô", edit_session: "Sửa giờ ca", extend_session: "Nối ca", new_session: "Nhận ca mới", reserve: "Đặt trước", unreserve: "Hủy đặt trước" };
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
    const deadline = (this.isOpen||this.isRunning) && start > now ? start : Date.parse(this.data.ends_at_iso);
    if(!Number.isFinite(deadline)) return "—";
    const remaining = Math.max(0,Math.floor((deadline-now)/1000));
    if(!remaining) return "Hết giờ dự kiến";
    const days=Math.floor(remaining/86400);
    const hh=String(Math.floor(remaining%86400/3600)).padStart(2,"0");
    const mm=String(Math.floor(remaining%3600/60)).padStart(2,"0");
    const ss=String(remaining%60).padStart(2,"0");
    return (days ? days+" ngày " : "")+`${hh}:${mm}:${ss}`;
  }
  get timerLabel() { return this.isSettling?"Chờ tổng kết":this.isFinished?"Kết quả chính thức":(this.isOpen||this.isRunning)&&Date.parse(this.data.starts_at_iso)>this.now+this.offset?"Bắt đầu sau":"Thời gian còn lại"; }
  get rankingTitle() { if(this.multiRanking)return "Xếp hạng theo hạng mục";return this.data.ranking_smallest ? "Xếp hạng cá nhỏ theo ô" : "Xếp hạng cá lớn theo ô"; }
  get selectedSeatLabel() { return this.activeSeat ? `Nhật ký ô ${this.activeSeat}` : (this.showManage ? "Nhật ký cân cá mới nhất" : "Nhật ký cá trực tiếp"); }
  get eligibleText() {
    const fish = this.data.qualifying_species || "Mọi loại cá";
    const weight = this.data.min_weight_kg;
    return fish + (Number(weight) > 0 ? ` · tối thiểu ${Number(weight).toLocaleString("vi-VN")} kg` : "");
  }
  decorate(r) {
    const latest = !r.voided && r.id === this.data.latest_id;
    const age = this.now + this.offset - Date.parse(r.weighed_at);
    return { ...r, rankLabel:rankText(r.rank), weight_label: r.weight_grams == null ? (r.in_bulk_weight?"1 con · Đã cân chung":"1 con · Chưa cân") : formatKg(r.weight_grams), has_weight:r.weight_grams!=null, clock: formatTime(r.weighed_at), caught_clock:r.catch_time_confirmed?"Đã xác nhận đúng giờ":formatTime(r.caught_at || r.weighed_at), latest, latestLabel: age >= 0 && age < 300000 ? "Vừa báo" : "Mới nhất" };
  }

  async refresh(force = false) {
    if (this.isDestroying || this.isDestroyed || this.args.paused || (this.busy && !force) || !this.canApplyRefresh(force)) { return; }
    if(this.inFlight){if(force)this.refreshQueued=true;return;}
    const seq = ++this.sequence;const requestedSeat=this.activeSeat;this.inFlight=true;
    try {
      const result = await ajax(`/giai-dau/${this.data.id}.json`, { data: { ...(this.activeSeat ? {seat:this.activeSeat}:{}), access:new URLSearchParams(window.location.search).get("access"), tv:this.tv?"true":"false",view:this.args.preview?"public":undefined,manager_pond_id:this.args.managerPondId } });
      if (seq !== this.sequence || requestedSeat!==this.activeSeat || this.isDestroying || this.isDestroyed || this.args.paused || !this.canApplyRefresh(force) || (this.busy && !force)) { return; }
      if(this.showManage && !result.can_manage){window.location.assign("/giai-dau");return;}
      const previous = this.lastId;
      this.lastId = result.latest_id || 0;
      const before=this.data;
      if((result.latest_id||0)>previous){
        this.freshUntil=Date.now()+5000;
        this.freshAwardKeys=(result.awards||[]).filter(a=>a.result&&JSON.stringify(a.result)!==JSON.stringify((before.awards||[]).find(b=>b.key===a.key)?.result)).map(a=>a.key);
      }
      if(JSON.stringify(result.gifts||[])!==JSON.stringify(before.gifts||[])||JSON.stringify(result.spontaneous_gifts||[])!==JSON.stringify(before.spontaneous_gifts||[])){this.freshGift=true;this.freshUntil=Date.now()+5000;}else{this.freshGift=false;}
      if(this.showManage&&before.status!==result.status)this.ownerPanelChoice="";
      this.data = result;
      this.draftCount = result.manual_count;
      this.offset = Date.parse(result.server_now) - Date.now();
      this.sync_error = false;
      if (this.sound && this.lastId > previous) { this.beep(); }
    } catch (error) {
      if (seq !== this.sequence || this.isDestroying || this.isDestroyed) { return; }
      const status = error?.jqXHR?.status || error?.status;
      if (status === 404 || status === 403) {
        // Deleted events must not continue to display stale rankings on TVs.
        window.location.assign("/giai-dau");
        return;
      }
      if (status === 422 && this.activeSeat && this.canApplyRefresh(force)) {
        this.activeSeat = null;
        return this.refresh(true);
      }
      this.sync_error = true;
    } finally {if(seq===this.sequence){this.inFlight=false;if(this.refreshQueued){this.refreshQueued=false;queueMicrotask(()=>this.refresh(true));}}}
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
      finished: "Chốt và công bố kết quả chính thức? Việc trao giải được ghi nhận riêng. Các kết quả tự động chưa xác nhận sẽ được chốt theo bảng xếp hạng hiện tại. Hạng mục đã thay đổi phải xác nhận lại.",
      reopened: "Mở lại giai đoạn tổng kết? Có thể cân bổ sung cá lên đúng giờ. Giải thủ công cần xác nhận lại.",
      cancelled: "Bạn muốn hủy giải này?",
    };
    if(target==="running"&&this.data.competition_entries?.length){
      const rows=this.data.competition_entries;
      messages.running="Bắt đầu thi đấu? "+rows.filter(r=>!r.seat).length+" suất chưa xếp ô; "+rows.filter(r=>!r.received_at).length+" chưa nhận ô.";
    }
    if (target === "settling" && this.now + this.offset < Date.parse(this.data.ends_at_iso)) {
      if (!window.confirm("Chưa đến giờ kết thúc dự kiến. Dừng thi đấu sớm ngay bây giờ? Cá lên sau thời điểm dừng không được tính.")) { return; }
    } else if (!window.confirm(messages[target])) { return; }
    const reason = target === "reopened" ? window.prompt("Lý do mở lại giải (3–200 ký tự):") : null;
    if (target === "reopened" && (reason === null || reason.trim().length < 3)) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/transition.json`, { type: "POST", data: { target, reason, entry_confirm: target === "running" ? "true" : "false", early_confirm: target === "settling" ? "true" : "false" } }));
  }

  @action openWeigh(n) {
    if (!this.canReport || this.busy) { return; }
    const requested = Number(n);
    const found = this.seats.find((s) => s.number === requested && !s.excluded);
    if(requested && !found){this.error="Ô không tham gia giải.";return;}
    this.draftSeat = found?.number || this.occupiedSeats[0]?.number || null;
    this.lateReport=this.lateSeatReceive;
    this.weighDraftKey=this.lateReport?"weigh-late-"+(found?.number||"general"):"weigh";
    this.clearPhoto();
    this.error = "";
    this.weighOptions = this.seats.filter(s=>!s.excluded).map(s=>({number:s.number, label:s.option_label+(s.occupied?" · Đang câu":s.supplemented?" · Đã bổ sung":s.reserved?" · Đã đặt":" · Chưa nhận ô"),initial:s.number===this.draftSeat}));
    this.reviewDraftState="automatic";this.reviewDraftReason="";
    this.quickReceive=false;this.quickStart="";this.quickEnd="";this.quickName="";this.quickSupplementConfirmed=false;
    this.weighKey=globalThis.crypto?.randomUUID?.() || (Date.now().toString(36)+"-"+Math.random().toString(36).slice(2)+"-"+Math.random().toString(36).slice(2));
    this.uploadProgress=null;this.uploadFailed=false;this.pendingWeighPayload=null;
    this.catchGift="";this.lateConfirmed=false;this.weighCaught="";this.weighNote="";this.weighWeight="";this.weighTime=false;this.weighUnit="kg";this.weighQuantity="1";this.weighWhen="";this.weighSpecies=this.defaultSpecies;this.weighSpeciesCustom=false;this.weighSuccess=null;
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
    if(this.args.onlyWeigh){this.args.onWeighClose?.();return;}
    requestAnimationFrame(() => document.getElementById("sorae-report-fab")?.focus());
  }

  @action modalKeydown(event) {
    if (event.key === "Escape") {
      event.preventDefault();
      this.closeWeigh();
    } else if (event.key === "Tab") {
      const controls = Array.from(event.currentTarget.querySelectorAll("button:not(:disabled), input:not(:disabled), select:not(:disabled), a[href]")).filter(e=>e.getClientRects().length);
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

  @action restoreWeighDraft(event){const fields=event.detail;this.weighUnit="kg";this.weighQuantity=typeof fields.fish_quantity==="string"?fields.fish_quantity:"1";if(typeof fields.species==="string"){this.weighSpecies=fields.species==="__custom__"?"":fields.species;this.weighSpeciesCustom=fields.species==="__custom__"||fields.species_choice==="__custom__";}this.weighWhen=fields.weighed_at||"";this.weighTime=Boolean(fields.weighed_at||fields.caught_at);this.catchGift=fields.catch_gift_id||"";this.lateConfirmed=fields.late_confirm===true;this.weighCaught=fields.caught_at||"";this.weighNote=fields.weigh_note||"";this.weighWeight=fields.weight_unit==="g"&&fields.weight_kg?String(Number(fields.weight_kg)/1000):fields.weight_kg||"";this.reviewDraftState="automatic";this.reviewDraftReason="";if(this.seats.some(s=>s.number===Number(fields.seat)&&!s.excluded))this.draftSeat=Number(fields.seat);this.quickReceive=fields.quick_receive==="true"||fields.quick_receive===true;this.quickStart=fields.quick_start||"";this.quickEnd=fields.quick_end||"";this.quickName=fields.quick_name||"";this.quickSupplementConfirmed=fields.quick_participation_confirm===true;const key=fields.request_key;if(typeof key==="string" && /^[a-zA-Z0-9-]{16,64}$/.test(key)){this.weighKey=key;this.error="Đã khôi phục nội dung nháp. Kiểm tra nhật ký nếu lần gửi trước chưa rõ kết quả; chọn lại ảnh nếu cần.";}}
  @action setWeighSeat(event) {
    const value = Number(event.target.value);
    if(this.draftSeat!==value){this.quickReceive=false;this.quickStart="";this.quickEnd="";this.quickName="";this.quickSupplementConfirmed=false;}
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
    const fields=Object.fromEntries(fd);
    fields.species=this.weighSpecies;delete fields.species_choice;
    if(this.data.competition){fields.review_status="automatic";delete fields.review_reason;}
    if(this.confirmationRequired){fields.late_report="true";fields.late_confirm=String(this.lateConfirmed);if(!this.lateConfirmed){delete fields.caught_at;delete fields.catch_gift_id;}}
    else{delete fields.late_confirm;delete fields.catch_gift_id;}
    if(this.quickReceive && this.canQuickReceive && !this.pendingWeighPayload){
      if(this.lateReport){
        if(!this.quickSupplementConfirmed){this.error="Hãy xác nhận cần thủ đã tham gia đúng giờ.";return;}
        fields.quick_supplement="true";fields.quick_participation_confirm="true";
        delete fields.quick_receive;delete fields.quick_end;
      }else{
        if(!this.quickStart || (this.quickEnd && Date.parse(this.quickEnd+"+07:00")<=Date.parse(this.quickStart+"+07:00"))){this.error="Kiểm tra giờ bắt đầu và hết ca.";return;}
        fields.quick_receive="true";fields.quick_end=this.quickEnd;
      }
      fields.quick_start=this.quickStart;fields.quick_name=this.quickName;fields.quick_reserved=String(Boolean(this.quickSeat.reserved));
    }
    if(fields.weight_kg){fields.weight_kg=String(fields.weight_kg).trim().replace(",",".");if(!this.pendingWeighPayload&&(!/^\d{1,4}(?:\.\d{1,3})?$/.test(fields.weight_kg)||Number(fields.weight_kg)<=0||Number(fields.weight_kg)>1000)){this.error="Nhập trọng lượng kg hợp lệ (tối đa 3 số thập phân).";return;}}
    delete fields.weight_unit;
    const payload = this.pendingWeighPayload || {...fields,seat:this.draftSeat,photo_data:this.photoData,request_key:this.weighKey};
    const previousAwards=JSON.stringify(this.data.awards||[]),previousGifts=JSON.stringify(this.data.gifts||[]);
    this.pendingWeighPayload=payload;
    this.uploadFailed=false;
    this.perform(async () => {
      try {
        await uploadWeighing(`/giai-dau/${this.data.id}/weighings.json`,payload,p=>{this.uploadProgress={...this.uploadProgress,...p};});
      } catch(e) { this.uploadFailed=!e.definitive; if(e.definitive){this.pendingWeighPayload=null;this.uploadProgress=null;} throw e; }
      clearDraft(draftElement); this.showWeigh = false;
      this.weighSuccess={seat:payload.seat,description:payload.weight_kg?formatKg(Number(payload.weight_kg)*1000):(payload.fish_quantity||1)+" con",previousAwards,previousGifts};
      this.clearPhoto();
      if(this.activeSeat) this.activeSeat = Number(payload.seat);
      requestAnimationFrame(() => document.getElementById("sorae-report-fab")?.focus());
    });
  }

  get awardChanged(){if(!this.weighSuccess)return false;const before=JSON.parse(this.weighSuccess.previousAwards);return (this.data.awards||[]).some(a=>a.result?.seat===Number(this.weighSuccess.seat)&&JSON.stringify(a.result)!==JSON.stringify(before.find(b=>b.key===a.key)?.result));}
  get newGiftSummary(){if(!this.weighSuccess)return [];const before=JSON.parse(this.weighSuccess.previousGifts).flatMap(g=>g.grants||[]);return (this.data.gifts||[]).flatMap(p=>{const added=(p.grants||[]).filter(g=>g.seat===Number(this.weighSuccess.seat)&&!before.some(b=>b.id===g.id));return added.length?[{id:p.id,title:p.title,reward:p.reward,count:added.length,pending:added.filter(g=>!g.approved).length}]:[];});}
  get giftChanged(){return this.newGiftSummary.length>0;}
  @action async saveSupplement(event) {
    event.preventDefault();
    if(this.busy || !this.receiveSupplement || !this.lateSeatReceive || !this.canSupplementCurrentSeat)return;
    const form=event.currentTarget;
    const seat=this.currentSeat.number;
    const report=event.submitter?.value==="report";
    if(!this.supplementConfirmed){this.error="Hãy xác nhận cần thủ đã tham gia trong thời gian quy định.";return;}
    const payload={...Object.fromEntries(new FormData(form)),seat,seat_action:"supplement",participation_confirm:"true"};
    let saved=false;
    await this.perform(async()=>{
      await ajax(`/giai-dau/${this.data.id}/seat-status.json`,{type:"POST",data:payload});
      clearDraft(form);this.receiveOpen=false;this.activeSeat=null;saved=true;
    });
    if(saved&&report)this.openWeigh(seat);
  }

  @action checkIn(event) {
    event.preventDefault();
    const draftElement=event.currentTarget;
    if (!this.currentSeat || this.currentSeat.occupied || !this.canReceiveSeat) { return; }
    const payload = Object.fromEntries(new FormData(event.currentTarget));
    if(!(Date.parse(payload.session_ends_at+"+07:00")>Date.parse(payload.session_starts_at+"+07:00"))){this.error="Giờ hết ca phải sau giờ bắt đầu.";return;}
    payload.seat = this.currentSeat.number;
    payload.seat_action = "check_in";
    this.perform(async()=>{await ajax(`/giai-dau/${this.data.id}/seat-status.json`, { type: "POST", data: payload });clearDraft(draftElement); this.receiveOpen=false;});
  }

  @action checkOut(n) {
    if (!this.canManageSeats || !window.confirm(`Trả ô ${n}? Kết quả cân trước đó vẫn được giữ.`)) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/seat-status.json`, { type: "POST", data: { seat: n, seat_action: "check_out" } }));
  }

  @action openCorrection(row) {
    if(this.busy)return;
    this.clearCorrectionPhoto();
    this.correction = { ...row, weight_kg: row.weight_grams == null ? "" : row.weight_grams / 1000,
      addingWeight:row.weight_grams==null&&!this.countOnly,
      weighed_local:row.weight_grams==null&&!this.countOnly?this.localDate(this.now+this.offset):row.weighed_local };
    this.error = "";
  }
  @action openSeatCorrection(row){
    this.activeSeat=null;this.ownerPanelChoice="history";this.openCorrection(row);
    requestAnimationFrame(()=>document.querySelector(".sorae-correction-form")?.scrollIntoView({block:"start"}));
  }
  @action setCorrectionField(field,e){if(this.correction)this.correction={...this.correction,[field]:e.target.value};}
  @action closeCorrection() { if(this.busy)return; this.clearCorrectionPhoto(); this.correction = null; }
  @action saveCorrection(event) {
    event.preventDefault();
    const draftElement=event.currentTarget;
    if (!this.correction || !this.showManage || this.correctionBusy) { return; }
    const id = this.correction.id;
    const data = Object.fromEntries(new FormData(event.currentTarget));
    if(this.correctionPhoto)data.photo_data=this.correctionPhoto;
    this.perform(async () => {
      await ajax(`/giai-dau/${this.data.id}/weighings/${id}.json`, { type: "PUT", data });
      clearDraft(draftElement); this.clearCorrectionPhoto(); this.correction = null;
    });
  }

  @action voidWeighing(id) {
    const reason = window.prompt("Lý do hủy lượt cân (lượt cân bị hủy không còn tính giải):");
    if (reason === null) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/weighings/${id}/void.json`, { type: "POST", data: { reason } }));
  }

  @action chooseSeat(n) {
    if(this.tv || this.busy) return;
    if(this.showManage&&this.ownerPanel!=="operations")this.ownerPanelChoice="seats";
    this.activeSeat = n;
    this.sessionMode = "";
    this.showReservation = false;
    this.receiveOpen=false;this.moveOpen=false;this.seatHistoryOpen=false;this.seatHistoryExpanded=false;
    this.defaultSession();
    this.refresh(true);
    requestAnimationFrame(()=>document.querySelector(this.args.preview?"#sorae-public-seat-detail button":"#sorae-seat-detail button")?.focus());
  }

  @action clearSeat() {
    if(this.busy || this.showWeigh) return;
    if(document.querySelector("#sorae-seat-detail .sm-form")&&!window.confirm("Đóng bảng ô và bỏ nội dung chưa lưu?"))return;
    if(this.showManage&&document.querySelector("#sorae-seat-detail form[data-sorae-dirty=true]") && !window.confirm("Đóng bảng ô? Nội dung nhập được giữ dưới dạng bản nháp trên thiết bị."))return;
    this.activeSeat = null;
    this.sessionMode = "";
    this.showReservation = false;
    this.refresh(true);
  }

  @action seatKeydown(e) { if(e.target.closest(".sl-gift-modal"))return; if(e.key==="Escape") {e.preventDefault();this.clearSeat();} else if(e.key==="Tab"){const controls=[...e.currentTarget.querySelectorAll("button:not(:disabled),input:not(:disabled),select:not(:disabled),a[href],summary")].filter(el=>el.getClientRects().length);const first=controls[0],last=controls.at(-1);if(e.shiftKey&&document.activeElement===first){e.preventDefault();last?.focus();}else if(!e.shiftKey&&document.activeElement===last){e.preventDefault();first?.focus();}} }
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
    <section class={{if this.tv "sorae-live sorae-live-tv" "sorae-live"}} data-continuous={{this.continuous}} data-tv-theme={{this.tvTheme}} data-view={{this.viewMode}} data-owner-panel={{this.ownerPanel}} data-public-panel={{this.publicPanel}} data-public-rank={{this.publicRank}} data-owner-phase={{this.ownerPhase}} id={{if this.tv "sorae-live-tv" (if @preview "sorae-public-detail" "sorae-live-detail")}}>
      {{#if this.tv}}
        <div class="sl-tv-stage" data-tools-idle={{this.tvToolsIdle}} data-expanded={{if this.tvExpanded "true" "false"}} {{on "pointermove" this.tvWake}} {{on "pointerdown" this.tvWake}} {{on "focusin" this.tvWake}}>
          <header class="sl-tv-header">
            <div class="sl-tv-brand">
              {{#if this.data.pond_logo.url}}<img src={{this.data.pond_logo.url}} alt="Logo hồ" />{{/if}}
              {{#if this.data.event_logo.url}}<img src={{this.data.event_logo.url}} alt="Logo giải" />{{/if}}
              <div><div class="sl-live-status" data-status={{this.data.status}}>{{this.data.status_label}}</div><h1>{{this.data.title}}</h1><p>{{this.data.pond_name}} {{this.data.address}}</p></div>
            </div>
            {{#if this.display.schedule}}<div class="sl-tv-clock" data-tone={{this.timerTone}}><span>{{this.timerLabel}}</span><strong data-density={{this.tvClockDensity}}>{{this.timer}}</strong><small>{{this.startClock}} – {{this.endClock}}</small></div>{{/if}}
            <div class="sl-tv-tools"><button class="sl-btn sl-icon-btn" type="button" title="Toàn màn hình" aria-label="Toàn màn hình" {{on "click" this.fullscreen}}>⛶</button><details class="sl054-tv-menu"><summary aria-label="Công cụ TV">⋯</summary><div><button type="button" class="sl-btn sl-tv-expand" aria-pressed={{this.tvExpanded}} {{on "click" this.toggleTVExpanded}}>{{if this.tvExpanded "Thu gọn" "Xem đủ"}}</button>
              <a class="sl-btn sl-icon-btn" href={{this.tvExit}} title="Thoát TV" aria-label="Thoát TV">↩</a>
              <button class="sl-btn sl-icon-btn" type="button" title="Chuông báo cá" aria-label="Chuông báo cá" aria-pressed={{this.sound}} {{on "click" this.toggleSound}}>{{if this.sound "🔔" "🔕"}}</button>
              <select aria-label="Nền TV" {{on "change" this.changeTVTheme}}><option value="auto">Theo Sorae</option><option value="light">Sáng</option><option value="dark">Tối</option></select>
              {{#if this.canShare}}<TournamentQR @path={{this.sharePath}} @live={{true}} @compact={{true}} />{{/if}}
            </div></details></div>
          </header>
          <div class="sl054-tv-metrics">
            {{#if this.display.booked}}<div><span>{{this.mainSeatLabel}}</span><strong>{{this.mainSeatCount}}{{#if this.display.capacity}} / {{if this.data.competition_capacity this.data.competition_capacity this.data.capacity}}{{/if}}</strong></div>{{else if this.display.capacity}}<div><span>Tổng ô</span><strong>{{this.data.capacity}}</strong></div>{{/if}}
            {{#if this.display.fish_count}}<div><span>Đã lên cá</span><strong>{{this.data.fish_count}}</strong></div><div><span>Ô có cá</span><strong>{{this.data.caught_seat_count}}</strong></div>{{/if}}
            {{#if this.showTotalWeight}}<div><span>Tổng cân</span><strong>{{this.totalWeight}}</strong></div>{{/if}}
          </div>
          {{#if this.showAwards}}<div class="sl-tv-awards" data-density={{this.tvAwardDensity}}>
            {{#each this.tvAwards key="key" as |a|}}
              <article data-kind={{a.kind}} data-fresh={{a.fresh}} data-result={{if a.result "yes" "no"}}>
                <h2 title={{a.title}}><span aria-hidden="true">{{a.awardIcon}}</span> {{a.title}}</h2>
                {{#if a.needs_reconfirm}}<small>Cần xác nhận lại</small>{{/if}}
                {{#if a.result}}
                  <div class="sl-tv-award-score">
                    <strong class="sl-tv-award-seat">Ô {{a.result.seat}}</strong>
                    {{#if a.isCount}}<strong class="sl-tv-award-value">{{#if a.result.score}}{{a.result.score}} điểm{{else}}{{a.result.fish_count}} con{{/if}}</strong>{{else if a.isWeight}}<strong class="sl-tv-award-value">{{a.result.weight_label}}</strong>{{/if}}
                  </div>
                  {{#if a.result.session_label}}<small class="sl-session-label">{{a.result.session_label}}</small>{{/if}}{{#if a.result.public_angler}}<b class="sl-tv-angler">{{a.result.public_angler}}</b>{{else if a.result.recipient}}<b class="sl-tv-angler">{{a.result.recipient}}</b>{{/if}}{{#if this.display.schedule}}{{#if a.weighClock}}<small>Giờ ghi nhận: {{a.weighClock}}</small>{{/if}}{{/if}}
                {{else}}<strong class="sl-tv-no-result">{{if a.manual "Chờ xác nhận" "Chưa có kết quả"}}</strong>{{/if}}
                {{#if a.prize}}<p title={{a.prize}}>{{a.prize}}</p>{{/if}}
              </article>
            {{/each}}
          </div>{{/if}}
          <div class="sl-tv-body" data-empty={{this.tvEmpty}} data-results={{if this.tvHasResults "yes" "no"}} data-gifts={{if this.tvHasGift "yes" "no"}}>
            {{#if this.tvHasResults}}{{#if this.tvEmpty}}<div class="sl054-tv-wait"><strong>{{if this.isFinished "Chưa có kết quả công bố" (if this.isSettling "Chờ tổng kết" "Đang chờ những lượt cá đầu tiên")}}</strong></div>{{else}}<div class="sl-tv-side">
              {{#if this.showRanking}}<section class="sl-tv-ranking" data-density={{this.tvRankDensity}}>
                <h2>{{this.tvRankingHeading}}</h2>
                <div class="sl-tv-rank-list">
                  {{#if this.showWeightRanking}}{{#if this.multiRanking}}{{#each this.tvCategoryRankings as |group|}}<h3 class="sl-tv-rank-sub">{{group.title}}</h3>{{#each group.rows as |r|}}<div class="sl-tv-rank-row sl-tv-multi-row" data-rank={{r.rank}}><span class="sl-tv-rank-number">#{{r.rank}}</span><strong class="sl-tv-row-seat">Ô {{r.seat}}{{#if r.public_angler}} · {{r.public_angler}}{{/if}}{{#if r.session_label}}<small class="sl-session-label">{{r.session_label}}</small>{{/if}}</strong><strong class="sl-tv-row-value">{{r.weight_label}}</strong><small>{{r.clock}}</small></div>{{else}}<small>Chưa có kết quả</small>{{/each}}{{/each}}{{else}}{{#each this.tvRanking as |r|}}
                    <div class="sl-tv-rank-row" data-rank={{r.rank}}><span class="sl-tv-rank-number">#{{r.rank}}</span><strong class="sl-tv-row-seat">Ô {{r.seat}}{{#if r.public_angler}} · {{r.public_angler}}{{/if}}{{#if r.session_label}}<small class="sl-session-label">{{r.session_label}}</small>{{/if}}</strong><strong class="sl-tv-row-value">{{r.weight_label}}</strong><small>{{r.clock}}</small></div>
                  {{else}}<p class="sl-tv-empty">Chưa có lượt cân hợp lệ.</p>{{/each}}{{/if}}{{/if}}
                  {{#if this.showMost}}{{#each this.tvCountRanking as |r|}}<div class="sl-tv-rank-row sl-tv-count-rank" data-rank={{r.rank}}><span class="sl-tv-rank-number">#{{r.rank}}</span><strong class="sl-tv-row-seat">Ô {{r.seat}}{{#if r.public_angler}} · {{r.public_angler}}{{/if}}{{#if r.session_label}}<small class="sl-session-label">{{r.session_label}}</small>{{/if}}</strong><strong class="sl-tv-row-value">{{#if this.data.points_ranking}}{{r.score}} điểm{{else}}{{r.fish_count}} con{{/if}}</strong><small>{{r.fish_count}} con</small></div>{{else}}<p class="sl-tv-empty">Chưa có cá đủ điều kiện.</p>{{/each}}{{/if}}
                </div>
              </section>{{/if}}
              {{#if this.showHistory}}<section class="sl-tv-recent" data-density={{this.tvRecentDensity}}>
                <h2>Cá vừa lên</h2>
                <div class="sl-tv-recent-list">
                  {{#each this.tvRecent key="id" as |r|}}
                    <div class="sl-tv-recent-row" data-latest={{if r.latest "yes" "no"}} data-fresh={{if r.latest this.fresh false}}>
                      {{#if r.photo_url}}<img src={{r.photo_url}} alt="Ảnh cân" />{{/if}}
                      <div class="sl-tv-recent-info"><div><strong class="sl-tv-row-seat">Ô {{r.seat}}{{#if r.public_angler}} · {{r.public_angler}}{{/if}}{{#if r.session_label}}<small class="sl-session-label">{{r.session_label}}</small>{{/if}}</strong><strong class="sl-tv-row-value">{{r.weight_label}}</strong></div><small>{{r.clock}} · {{if r.species r.species "Chưa ghi loại cá"}}</small></div>
                    </div>
                  {{else}}<p class="sl-tv-empty">Chưa có lượt cân.</p>{{/each}}
                </div>
              </section>{{/if}}
            </div>{{/if}}{{/if}}
              {{#if this.tvHasGift}}<section class="sl-tv-gifts" data-fresh={{if this.freshGift this.fresh false}}><h2>Rung &amp; quà</h2>{{#each this.tvGifts key="id" as |g|}}<div><span>{{g.title}} · {{g.reward}}{{#if g.paused}} · Tạm dừng{{/if}}</span>{{#if this.display.gift_stock}}<strong>{{if g.limited g.remaining "Không giới hạn"}}</strong>{{/if}}</div>{{/each}}{{#each this.tvSpontaneous key="id" as |g|}}<div><span>Ô {{g.seat}}{{#if g.public_angler}} · {{g.public_angler}}{{/if}} · {{g.title}}</span>{{#if g.value}}<strong>{{g.value}}</strong>{{/if}}</div>{{/each}}{{#if this.tvMoreGifts}}<small>+{{this.tvMoreGifts}} chương trình khác</small>{{/if}}</section>{{/if}}
          </div>
          <footer class="sl-tv-footer"><span>SORAE TRỰC TIẾP · {{if this.isFinished "Kết quả chính thức" "Kết quả tạm thời"}}</span><span>{{if this.sync_error "Mất kết nối · Đang thử lại" "Tự đồng bộ khoảng 20 giây"}}</span></footer>
        </div>
      {{else}}
      {{#unless @onlyWeigh}}
      {{#unless this.tv}}
        {{#if this.showManage}}
          {{#unless this.continuous}}<nav class="sl049-owner-nav" aria-label="Chức năng điều hành">
            {{#each this.ownerTabs key="key" as |t|}}<button type="button" aria-pressed={{t.active}} disabled={{this.busy}} {{on "click" (fn this.selectOwnerPanel t.key)}}><span aria-hidden="true">{{t.icon}}</span>{{t.label}}</button>{{/each}}
          </nav>
          <div class="sl049-quick"><strong>{{this.ownerPhaseLabel}}</strong><div>
            {{#unless this.managerUnified}}{{#if this.canReport}}<button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.openWeigh 0)}}>+ {{if this.isSettling "Báo cá bổ sung / Cân cá" "Báo cá / Cân cá"}}</button>{{/if}}{{/unless}}
            {{#if this.isRunning}}{{#unless this.managerUnified}}<button class="sl-btn" type="button" {{on "click" (fn this.selectOwnerPanel "operations")}}>Quản lý ca câu</button>{{#if this.showSeats}}<button class="sl-btn" type="button" {{on "click" (fn this.selectOwnerPanel "seats")}}>Sơ đồ ô</button>{{/if}}{{/unless}}<button class="sl-btn" type="button" {{on "click" (fn this.selectOwnerPanel "gifts")}}>Rung &amp; quà</button>{{/if}}
            {{#if this.isSettling}}{{#if this.showHistory}}<button class="sl-btn" type="button" {{on "click" (fn this.selectOwnerPanel "history")}}>Kiểm tra nhật ký cá</button>{{/if}}{{/if}}
            {{#if this.isFinished}}{{#if this.showAwards}}<button class="sl-btn" type="button" {{on "click" (fn this.selectOwnerPanel "awards")}}>Kết quả &amp; trao giải</button>{{/if}}<button class="sl-btn" type="button" {{on "click" (fn this.selectOwnerPanel "gallery")}}>Ảnh trao giải</button>{{/if}}
          </div></div>{{/unless}}
        {{else}}
        {{#unless this.continuous}}<nav class="sl-section-nav sl052-public-tabs" aria-label="Nội dung giải đấu">{{#each this.publicTabs key="key" as |t|}}<button type="button" class="sl-btn" aria-pressed={{t.active}} {{on "click" (fn this.selectPublicPanel t.key)}}>{{t.label}}</button>{{/each}}</nav>{{/unless}}
        {{/if}}
      {{/unless}}
<div class="sl-scoreboard-hero {{unless this.showManage "sl-spectator-hero"}}">
      <header class="sl-header sl-header-v38">
        <div class="sorae-brand-row sl-brand-v38"><div class="sl-brand-logos">
          {{#if this.data.pond_logo.url}}<img src={{this.data.pond_logo.url}} alt="Logo hồ câu" />{{/if}}
          </div>
          <div class="sl-brand-text">
          <div class="sl-live-status" data-status={{this.data.status}}><span class="sl-status-dot" aria-hidden="true"></span>{{this.data.status_label}}</div>
          <h1>{{this.data.title}}</h1>
          <p class="sl-pond-name">{{#if this.data.pond_path}}<a href={{this.data.pond_path}}>{{this.data.pond_name}}</a>{{else}}{{this.data.pond_name}}{{/if}}</p>
          <details class="sl-hero-info"><summary>Thông tin hồ &amp; BTC</summary><p>{{this.data.address}}</p>{{#if this.data.owner_info}}<a class="sorae-owner" href={{this.data.owner_info.path}}>{{#if this.data.owner_info.avatar_url}}<img src={{this.data.owner_info.avatar_url}} alt="" loading="lazy"/>{{/if}}@{{this.data.owner_info.username}}</a>{{/if}}</details>
          </div>
        </div>
        {{#if this.data.event_logo.url}}<div class="sl-event-banner"><img src={{this.data.event_logo.url}} alt="Banner giải câu" /></div>{{/if}}
        <div class="sl-header-actions">
          <a class="sl-btn sl-icon-btn" href={{this.tvLink}} target="_blank" rel="noopener noreferrer" aria-label="Trình chiếu TV" title="Trình chiếu TV">🖥 <span>TV</span></a>
          {{#if this.canShare}}<ShareTournament @id={{this.data.id}} @path={{this.sharePath}} @title={{this.data.title}} @live={{true}} @compact={{true}} />{{/if}}
          <button class="sl-btn sl-icon-btn sl-sound-btn" type="button" aria-label="Chuông báo cá" title="Chuông báo cá" aria-pressed={{this.sound}} {{on "click" this.toggleSound}}>{{if this.sound "🔔" "🔕"}} <span>Chuông</span></button>
                {{#if this.showManage}}
        <div class="sl-event-controls">
          {{#if this.isOpen}}<button type="button" class="sl-btn sl-primary" title="Nút Báo cá xuất hiện sau khi bắt đầu." disabled={{this.busy}} {{on "click" (fn this.transition "running")}}>▶ {{if this.data.competition "Bắt đầu giải đấu" "Bắt đầu chương trình"}}</button>{{/if}}
          {{#if this.isRunning}}<button type="button" class="sl-btn sl-danger-action" disabled={{this.busy}} {{on "click" (fn this.transition "settling")}}>■ Kết thúc {{if this.data.competition "thi đấu" "giờ chương trình"}}</button>{{/if}}
          {{#if this.isSettling}}<button type="button" class="sl-btn sl-primary" title="Vẫn cân bổ sung cá lên đúng giờ trước khi công bố." disabled={{this.busy}} {{on "click" (fn this.transition "finished")}}>{{if this.data.competition "🏆 Chốt & công bố kết quả" "Hoàn tất chương trình"}}</button>{{/if}}
          {{#if this.isFinished}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.transition "reopened")}}>↶ Mở lại tổng kết</button>{{/if}}
        </div>
      {{/if}}

        </div>
      </header>
      {{#if this.display.schedule}}<div class="sl-time">
        <div><span>Bắt đầu {{if this.data.competition "thi đấu" "chương trình"}}</span><strong>{{this.data.starts_label}}</strong></div>
        <div class="sl-countdown">{{#if this.showManage}}{{#if this.isOpen}}<span>Trạng thái</span><strong>Chờ bắt đầu</strong>{{else}}<span>{{this.timerLabel}}</span><strong>{{this.timer}}</strong>{{/if}}{{else}}<span>{{this.timerLabel}}</span><strong>{{this.timer}}</strong>{{/if}}</div>
        <div><span>{{if this.isFinished "Công bố kết quả" (if this.isSettling "Dừng thi đấu" "Kết thúc dự kiến")}}</span><strong>{{if this.isFinished this.data.finished_at (if this.isSettling this.data.stopped_at this.data.ends_label)}}</strong></div>
      </div>

      {{/if}}
      {{#if this.sync_error}}
        <p class="sl-warning" role="status">Mất kết nối cập nhật. Đang thử lại… <button type="button" class="sl-btn" {{on "click" this.refreshNow}}>Tải lại dữ liệu</button></p>
      {{/if}}
      {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}

      <div class="sl-stats sl-primary-stats">
        {{#if this.display.booked}}<div><span>{{this.mainSeatLabel}}</span><strong>{{this.mainSeatCount}}{{#if this.display.capacity}}<small> / {{if this.data.competition_capacity this.data.competition_capacity this.data.capacity}}</small>{{/if}}</strong></div>{{else if this.display.capacity}}<div><span>Tổng ô</span><strong>{{this.data.capacity}}</strong></div>{{/if}}
        {{#if this.display.fish_count}}<div><span>Số cá đã lên</span><strong>{{this.data.fish_count}}</strong>{{#unless this.weightRequired}}{{#unless this.countOnly}}<small>Đã cân riêng: {{this.data.weighed_count}} con{{#if this.data.bulk_only_count}} · Cân chung: {{this.data.bulk_only_count}} con{{/if}}</small>{{/unless}}{{/unless}}</div>{{/if}}
        {{#if this.display.fish_count}}<div><span>Ô đã lên cá</span><strong>{{this.data.caught_seat_count}}</strong></div>{{/if}}
        {{#if this.showTotalWeight}}<div><span>Tổng cân</span><strong>{{this.totalWeight}}</strong></div>{{/if}}
      </div>
      <div class="sl-secondary-stats">
        {{#if this.display.booked}}<div><span>Suất đã đặt</span><b>{{this.data.manual_count}}{{#if this.display.capacity}} / {{if this.data.competition_capacity this.data.competition_capacity this.data.capacity}}{{/if}}</b>{{#if this.display.capacity}}<progress aria-label="Số suất đã đặt" max={{if this.data.competition_capacity this.data.competition_capacity this.data.capacity}} value={{this.data.manual_count}}></progress>{{/if}}</div>{{/if}}
        {{#if this.display.available}}<div><span>Chưa đặt</span><b>{{this.data.available_count}}</b></div>{{/if}}
        {{#if this.display.booked}}<div><span>Giữ trước chưa đến</span><b>{{this.data.reserved_count}}</b></div>{{/if}}
        {{#if this.data.competition}}{{#if this.display.fish_count}}<div><span>Cá đạt điều kiện chung</span><b>{{this.data.eligible_count}}</b></div>{{/if}}{{/if}}
      </div>
      </div>



      {{#if this.continuous}}
        {{#unless this.showManage}}{{#each this.latestPublicFish as |fish|}}<div class="sl054-live-latest"><span>🐟 Cá mới nhất · Ô {{fish.seat}}</span><strong>{{fish.weight_label}}</strong><small>{{fish.clock}}</small></div>{{/each}}{{/unless}}
        <nav class="sl-section-nav sl054-nav" aria-label="Nội dung giải đấu" {{continuousNav}}>{{#each this.continuousTabs key="key" as |t|}}<button type="button" class="sl-btn" data-key={{t.key}}>{{t.icon}} {{t.label}}</button>{{/each}}</nav>
      {{/if}}
      {{#if this.showAwards}}
      <section data-owner-group="awards" class="sl-award-section" id={{if @preview "sorae-public-award-section" "sorae-award-section"}} data-tv-section="awards">
        {{#if this.data.award_delivery_summary}}<div class="sl-competition-stats"><div><small>Hạng mục có người nhận</small><strong>{{this.data.award_delivery_summary.total}}</strong></div><div><small>Đã trao</small><strong>{{this.data.award_delivery_summary.delivered}}</strong></div><div><small>Cần đối soát trao giải</small><strong>{{this.data.award_delivery_summary.conflicts}}</strong></div></div>{{/if}}
        <div class="sl-section-head"><h2>🏆 Hạng mục trao giải</h2><span class="sl-muted">{{if this.isFinished "Kết quả chung cuộc" "Kết quả tạm thời"}}</span></div>
        {{#if this.data.one_award_per_seat}}<p class="sl-muted">Mỗi lượt câu chỉ nhận một giải. Giải tự động theo ưu tiên; kết quả tổng cân, cá đầu/cuối đã xác nhận được giữ riêng.</p>{{/if}}
        <div class="sl-awards">
          {{#each this.awards key="key" as |award|}}
            <article class="sl-award" data-kind={{award.kind}}>
              <div class="sl-award-head"><span><span aria-hidden="true">{{award.awardIcon}}</span> {{award.title}}</span><span>{{award.statusLabel}}</span></div>
              {{#if award.criteria}}<p class="sl-muted">{{award.criteria}}</p>{{/if}}
              {{#if award.countRule}}<p class="sl-muted">{{award.countRule}}</p>{{/if}}
              {{#if award.species}}<p class="sl-muted">Loại cá: {{award.species}}</p>{{/if}}
              {{#if award.targetLabel}}<p class="sl-muted">Mục tiêu: {{award.targetLabel}}</p>{{/if}}
              {{#if award.result}}
                <div class="sl-award-main">
                  <div><span>Ô câu</span><strong>{{award.result.seat}}</strong></div>
                  <div>
                    {{#if award.isWeight}}
                      <span>{{if award.isTotal "Tổng trọng lượng" "Trọng lượng"}}</span><strong>{{award.result.weight_label}}</strong>{{#if award.isTotal}}{{#if award.manual}}<small>Do nhà hồ công bố</small>{{else}}<small>{{award.result.fish_count}} con</small>{{/if}}{{else}}<small>{{#if award.result.owner_adjusted}}Nhà hồ xác nhận{{else}}{{award.result.clock}} {{award.result.species}}{{/if}}</small>{{/if}}
                    {{else if award.isCount}}
                      <span>{{if award.result.score "Điểm quy đổi" "Cá đủ điều kiện"}}</span><strong>{{#if award.result.score}}{{award.result.score}} điểm{{else}}{{award.result.fish_count}} con{{/if}}</strong>{{#if award.result.score}}<small>{{award.result.fish_count}} con hợp lệ</small>{{/if}}
                    {{else}}
                      {{#if award.isManualTime}}{{#if award.result.clock}}<span>Giờ lên cá</span><strong>{{award.result.clock}}</strong>{{/if}}{{/if}}{{#if award.result.recipient}}<span>Cần thủ</span><b>{{award.result.recipient}}</b>{{/if}}
                      {{#if award.result.note}}<small>{{award.result.note}}</small>{{/if}}
                      <small>Đã xác nhận {{award.result.confirmed_label}}</small>
                    {{/if}}
                  </div>
                </div>
              {{else}}
                <p class="sl-no-result">{{if award.manual "Chưa công bố" "Chưa có ô đủ điều kiện"}}</p>{{#if this.showManage}}{{#if award.isCount}}<small class="sl-muted">Kiểm tra loại cá, ngưỡng cân, giờ lên cá và ưu tiên mỗi lượt câu một giải. Số đầu cá tổng không phải số cá tính giải.</small>{{/if}}{{/if}}
              {{/if}}
              {{#if award.result.session_label}}<small class="sl-session-label">{{award.result.session_label}}</small>{{/if}}{{#if award.result.public_angler}}<div class="sl-award-angler">{{award.result.public_angler}}</div>{{/if}}
              <div class="sl-prize">{{if award.prizeLabel award.prizeLabel "Chưa công bố phần thưởng"}}</div>
              <PrizePhoto @award={{award}} @eventId={{this.data.id}} @manage={{false}} />
              {{#if award.delivered}}<p class="sl-delivery-confirmed">✓ Đã trao {{award.delivery_label}}</p>{{/if}}
              {{#if this.showManage}}{{#if this.isFinished}}{{#if award.delivery_conflict}}<div class="sl-competition-actions"><small>⚠ Kết quả đã thay đổi sau lần trao trước.</small><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.cancelHandover award)}}>Hủy ghi nhận cũ</button></div>{{else if award.delivery_token}}<div class="sl-competition-actions">{{#if award.delivery_conflict}}<small>⚠ Kết quả đã thay đổi sau lần trao trước. Kiểm tra và hủy xác nhận cũ.</small>{{else}}<button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.handover award)}}>{{if award.delivered "Sửa ghi nhận trao giải" "✓ Xác nhận đã trao"}}</button>{{/if}}{{#if award.delivered}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.cancelHandover award)}}>Hủy ghi nhận</button>{{else if award.delivery_conflict}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.cancelHandover award)}}>Hủy ghi nhận cũ</button>{{/if}}</div>{{/if}}{{/if}}{{/if}}
              {{#if this.showManage}}<details class="sl-award-tools"><summary>⚙ Quản lý giải thưởng</summary>
              {{#if this.canEditMost}}{{#if award.isCount}}
                {{#if award.editingMost}}<div class="sl-most-criteria">
                  {{#if award.mostError}}<p role="alert" class="sl-warning">{{award.mostError}}</p>{{/if}}
                  <form {{draftForm this.draftScope award.draftKey true}} {{on "sorae-restore" this.restoreMost}} {{on "submit" (fn this.saveMostCriteria award.key)}}>
                    <label>Loại cá<select name="species_scope" {{on "change" (fn this.setMost "species_scope")}}><option value="all" selected={{award.mostScopeAll}}>Mọi loại cá</option><option value="common" selected={{award.mostScopeCommon}}>Theo loại cá chung</option><option value="specific" selected={{award.mostScopeSpecific}}>Loại cá riêng</option></select></label>
                    {{#unless award.mostScopeAll}}<label>Loại cá riêng<input name="species" maxlength="80" value={{this.mostDraft.species}} required={{award.mostScopeSpecific}} {{on "input" (fn this.setMost "species")}} /></label>{{/unless}}
                    <label>Ngưỡng cân (kg; 0 = không cần cân, trống = theo chung)<input name="min_kg" type="number" min="0" max="1000" step="0.001" value={{this.mostDraft.min_kg}} {{on "input" (fn this.setMost "min_kg")}} /></label>
                    <label>Lý do điều chỉnh<input name="reason" minlength="3" maxlength="200" required value={{this.mostDraft.reason}} {{on "input" (fn this.setMost "reason")}} /></label>
                    <div class="sl-header-actions"><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Áp dụng tiêu chí</button><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.cancelMost}}>Đóng</button></div>
                  </form>
                </div>{{else}}<button class="sl-btn" type="button" {{on "click" (fn this.openMost award)}}>Điều chỉnh tiêu chí đầu cá</button>{{/if}}
              {{/if}}{{/if}}
              {{#if this.showManage}}{{#if award.financePath}}<a class="sl-btn" href={{award.financePath}}>Ghi chi / cấn trừ thưởng</a>{{/if}}{{/if}}
              <PrizePhoto @award={{award}} @eventId={{this.data.id}} @manage={{this.showManage}} @hideImage={{true}} @onRefresh={{this.refreshMedia}} />
              {{#unless award.manual}}
                {{#if award.canConfirm}}
                  <div class="sl-header-actions sl-auto-award-actions">
                    {{#if award.has_candidate}}<button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.confirmAutomatic award)}}>{{if award.confirmed "Xác nhận theo bảng xếp hạng" "Xác nhận kết quả"}}</button>{{/if}}
                    <button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.openManualAward award.key)}}>{{if award.editing "Đóng" "Sửa kết quả"}}</button>
                  </div>

                {{/if}}
              {{/unless}}
              {{#if award.manual}}
                {{#if award.canConfirm}}
                  <div class="sl-header-actions">
                    <button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.openManualAward award.key)}}>{{if award.editing "Đóng biểu mẫu" (if award.result "Sửa kết quả" "Xác nhận nhận giải")}}</button>
                    {{#if award.result}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.removeManualAward award.key)}}>Gỡ kết quả</button>{{/if}}
                  </div>

                {{/if}}
              {{/if}}
              </details>{{/if}}
            </article>
          {{/each}}
        </div>
        {{#if this.hasManualAwards}}{{#unless this.isFinished}}<p class="sl-muted">Nhà hồ xác nhận hoặc sửa kết quả từng hạng mục. Kết quả tự động thay đổi sau khi xác nhận cần được kiểm tra lại.</p>{{/unless}}{{/if}}
      </section>
      {{/if}}
        {{#if this.showManage}}{{#each this.awards key="key" as |award|}}{{#if award.canConfirm}}{{#if award.editing}}
        <div class="sl-seat-overlay sl-award-overlay">
          <button type="button" class="sl-seat-shade" aria-label="Đóng" {{on "click" this.closeAwardEditor}}></button>
          <div class="sl-seat-detail sl-award-dialog" role="dialog" aria-modal="true" aria-label="Xác nhận nhận giải" {{on "keydown" this.awardKeydown}}>
            <div class="sl-section-head"><h3>🏆 {{award.title}}</h3><button class="sl-btn sl-icon-btn" type="button" aria-label="Đóng" {{on "click" this.closeAwardEditor}}>×</button></div>
            <strong>{{award.prizeLabel}}</strong>
            {{#if award.result}}<p class="sl-muted">Kết quả hiện tại: Ô {{award.result.seat}} · {{award.statusLabel}}</p>{{/if}}
            {{#if award.activeError}}<p class="sl-warning" role="alert">{{award.activeError}}</p>{{/if}}
            {{#if award.manual}}<form class={{if award.isManualTime "sl-manual-award-form sl-manual-time-form" "sl-manual-award-form"}} {{draftForm this.draftScope award.draftKey true}} {{on "sorae-restore" this.restoreManual}} {{on "submit" (fn this.confirmManualAward award.key)}}>
                      <label>Ô nhận giải<input name="seat" type="number" min="1" max={{this.data.capacity}} step="1" required value={{this.awardDraft.seat}} {{on "input" (fn this.setAwardField "seat")}} /></label><div class="sl-award-seat-picker" aria-label="Chọn ô nhận giải">{{#each this.awardSeatChoices key="n" as |choice|}}<button type="button" class="sl-btn" aria-pressed={{choice.selected}} title={{choice.label}} {{on "click" (fn this.selectAwardSeat choice.n)}}>{{choice.n}}</button>{{/each}}</div><p class="sl-muted">{{this.selectedAwardSeat}}</p>{{#if this.awardSessionChoices.length}}<label>Lượt nhận giải<select name="session_key" required {{on "change" (fn this.setAwardField "session_key")}}><option value="">Chọn lượt câu</option>{{#each this.awardSessionChoices key="key" as |v|}}<option value={{v.key}} selected={{v.selected}}>{{v.label}}</option>{{/each}}</select></label>{{/if}}
                      {{#if award.isTotal}}<label>Tổng trọng lượng (kg)<input name="weight_kg" type="number" min="0.001" max="1000" step="0.001" required value={{this.awardDraft.weight_kg}} {{on "input" (fn this.setAwardField "weight_kg")}} /></label>{{/if}}
                      {{#if award.isManualTime}}
                        <label class="sl-manual-time-toggle"><input name="award_time_enabled" type="checkbox" value="true" checked={{this.awardDraft.award_time_enabled}} {{on "change" this.toggleAwardTime}} /> Ghi nhận giờ lên cá (tùy chọn)</label>
                        {{#if this.awardDraft.award_time_enabled}}
                          <div class="sl-manual-time-grid">
                            <label>Ngày<input name="award_day" type="date" value={{this.awardDraft.award_day}} required {{on "input" (fn this.setAwardField "award_day")}} /></label>
                            <label>Giờ (24h)<input name="award_clock" type="text" inputmode="numeric" maxlength="5" pattern="(?:[01][0-9]|2[0-3]):[0-5][0-9]" title="Nhập giờ từ 00:00 đến 23:59" placeholder="HH:mm" value={{this.awardDraft.award_clock}} required {{on "input" this.setAwardClock}} /></label>
                          </div>
                          <button type="button" class="sl-btn sl-manual-time-now" disabled={{this.busy}} {{on "click" this.useCurrentAwardTime}}>◷ Lấy ngày giờ hiện tại</button>
                        {{/if}}
                        <label>Ghi chú (tùy chọn)<textarea name="note" maxlength="500" rows="2" placeholder="Nhập ghi chú nếu có…" value={{this.awardDraft.note}} {{on "input" (fn this.setAwardField "note")}}></textarea></label>
                        <button class="sl-btn sl-primary sl-manual-time-publish" type="submit" disabled={{this.busy}}>Lưu &amp; công bố</button>
                      {{else}}
                        <label>Tên cần thủ công khai (không bắt buộc)<input name="recipient" maxlength="100" value={{this.awardDraft.recipient}} {{on "input" (fn this.setAwardField "recipient")}} /></label>
                        <label>Thành tích / lý do trao giải<textarea name="note" maxlength="500" rows="2" value={{this.awardDraft.note}} {{on "input" (fn this.setAwardField "note")}}></textarea></label>
                        <button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Lưu và công bố</button>
                      {{/if}}
                    </form>{{else}}<form class="sl-manual-award-form" {{on "submit" (fn this.saveAutomatic award.key)}}>
                      <label>Ô nhận giải<input name="seat" type="number" min="1" max={{this.data.capacity}} step="1" required value={{this.awardDraft.seat}} {{on "input" (fn this.setAwardField "seat")}} /></label><div class="sl-award-seat-picker" aria-label="Chọn ô nhận giải">{{#each this.awardSeatChoices key="n" as |choice|}}<button type="button" class="sl-btn" aria-pressed={{choice.selected}} title={{choice.label}} {{on "click" (fn this.selectAwardSeat choice.n)}}>{{choice.n}}</button>{{/each}}</div><p class="sl-muted">{{this.selectedAwardSeat}}</p>{{#if this.awardSessionChoices.length}}<label>Lượt nhận giải<select name="session_key" required {{on "change" (fn this.setAwardField "session_key")}}><option value="">Chọn lượt câu</option>{{#each this.awardSessionChoices key="key" as |v|}}<option value={{v.key}} selected={{v.selected}}>{{v.label}}</option>{{/each}}</select></label>{{/if}}
                      {{#if award.isCount}}<label>Số cá<input name="fish_count" type="number" min="1" step="1" required value={{this.awardDraft.fish_count}} {{on "input" (fn this.setAwardField "fish_count")}} /></label>
                      {{else if award.isManualTime}}<label>Giờ lên cá (tùy chọn)<DateTime @name="caught_at" @value={{this.awardDraft.caught_at}} /></label>
                      {{else}}<label>Trọng lượng (kg)<input name="weight_kg" type="number" min="0.001" max="1000" step="0.001" required value={{this.awardDraft.weight_kg}} {{on "input" (fn this.setAwardField "weight_kg")}} /></label>{{/if}}
                      <label>Lý do điều chỉnh<input name="reason" minlength="3" maxlength="200" required value={{this.awardDraft.reason}} {{on "input" (fn this.setAwardField "reason")}} /></label>
                      <small class="sl-muted">Chỉ thay đổi kết quả giải, không thay đổi nhật ký cá.</small>
                      <button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Lưu &amp; công bố</button>
                    </form>{{/if}}
            {{#if award.financePath}}<p class="sl-muted">Nếu đã ghi chi hoặc cấn trừ thưởng, kiểm tra lại đối soát khi thay đổi kết quả.</p><a class="sl-btn" href={{award.financePath}}>Ghi chi / cấn trừ thưởng</a>{{/if}}
            <button type="button" class="sl-btn" {{on "click" this.closeAwardEditor}} disabled={{this.busy}}>Đóng</button>
          </div>
        </div>{{/if}}{{/if}}{{/each}}{{/if}}
      {{#unless this.showManage}}{{#unless this.continuous}}{{#if this.showHistory}}<section class="sl-panel sl052-overview-recent"><h2>🐟 Cá vừa lên</h2>{{#each this.publicRecent key="id" as |r|}}<div class="sl052-recent-row"><strong>Ô {{r.seat}}</strong><span>{{r.clock}}</span><strong>{{r.weight_label}}</strong></div>{{else}}<p>Chưa có lượt cá.</p>{{/each}}<button type="button" class="sl-btn" {{on "click" (fn this.selectPublicPanel "history")}}>Xem nhật ký cá</button></section>{{/if}}{{/unless}}{{/unless}}
      {{#if this.showRoster}}<section data-owner-group="roster" class="sl-panel" id="sorae-roster-section"><details open><summary>Danh sách thi đấu &amp; kết quả bốc ô</summary><label>Tìm STT, tên hoặc ô<input type="search" value={{this.rosterQuery}} {{on "input" this.searchRoster}} /></label><div class="sl-public-roster">{{#each this.roster key="entry_number" as |r|}}<div><strong>STT {{r.entry_number}}</strong><span>{{r.name}}</span><span>{{if r.seat "Ô" "Chưa bốc"}} {{r.seat}}</span></div>{{else}}<p>Không tìm thấy suất.</p>{{/each}}</div></details></section>{{/if}}
      {{#unless this.data.competition}}
      {{#if this.showGiftSection}}
        <div class="sl049-gift-group" data-owner-group="gifts"><Gifts @preview={{@preview}} @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} /></div>
        {{#if this.showSpontaneousGiftSection}}<section data-owner-group="gifts" class="sl-panel" data-tv-section="awards"><SpontaneousGifts @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} /></section>{{/if}}
      {{/if}}
      {{/unless}}
      {{#if this.showManage}}{{#unless this.managerUnified}}{{#if this.data.competition}}<div data-owner-group="prepare"><CompetitionEntries @data={{this.data}} @pondId={{@managerPondId}} @onRefresh={{this.refreshMedia}} @onSeat={{this.chooseSeat}} /></div>{{/if}}{{/unless}}{{/if}}
      {{#if this.showSeatSection}}<section data-owner-group="seats" class="sl-panel" id={{if @preview "sorae-public-seat-section" "sorae-seat-section"}} data-tv-section="seats">
        {{#unless this.showManage}}<div class="sl052-public-range"><input type="search" inputmode="numeric" placeholder="Tìm số ô" aria-label="Tìm số ô" value={{this.publicSeatQuery}} {{on "input" this.searchPublicSeat}} />{{#each this.ownerSeatGroups as |g|}}<button type="button" class="sl-btn" aria-pressed={{g.active}} {{on "click" (fn this.changeOwnerSeatRange g.i)}}>{{g.label}}</button>{{/each}}<button type="button" class="sl-btn" aria-pressed={{this.ownerAllSeats}} {{on "click" this.toggleOwnerAllSeats}}>Tất cả</button></div>{{/unless}}
        <div class="sl-section-head"><h2>▦ Sơ đồ {{#if this.display.capacity}}{{this.data.capacity}} {{/if}}ô câu</h2><div class="sl-header-actions">{{#if this.showManage}}{{#if this.data.competition}}{{#if this.isOpen}}<button type="button" class="sl-btn" {{on "click" this.openCompetitionLocks}}>🔒 Khóa ô câu</button>{{/if}}{{/if}}{{/if}}<span class="sl-muted">Bấm ô để xem nhật ký</span></div></div>
        <div class="sl-seat-legend" data-owner-legacy="true">
          {{#if this.display.booked}}<span><i data-state="empty"></i>Trống</span><span><i data-state="reserved"></i>Đã đặt</span><span><i data-state="active"></i>Đang câu</span>{{#if this.hasSupplementedSeats}}<span><i data-state="supplemented"></i>Đã bổ sung</span>{{/if}}{{#if this.display.sessions}}<span><i data-state="late"></i>Quá giờ</span>{{/if}}{{/if}}
        </div>
        <div class="sl-seat-modes">{{#each this.seatModes as |m|}}<button type="button" class={{if m.active "sl-btn sl-primary" "sl-btn"}} aria-pressed={{m.active}} {{on "click" (fn this.setSeatMode m.key)}}><span aria-hidden="true">{{m.icon}}</span> {{m.label}}</button>{{/each}}</div>
        {{#if this.showManage}}{{#if this.seatListMode}}<div class="sl050-seat-counters">{{#each this.ownerSeatCounters key="key" as |c|}}<button type="button" data-state={{c.key}} aria-pressed={{c.active}} {{on "click" (fn this.filterOwnerSeats c.key)}}><small>{{c.label}}</small><strong>{{c.count}}</strong></button>{{/each}}</div><div class="sl050-ranges">{{#each this.ownerSeatGroups key="i" as |g|}}<button type="button" class={{if g.active "sl-btn sl-primary" "sl-btn"}} {{on "click" (fn this.changeOwnerSeatRange g.i)}}>{{g.label}}</button>{{/each}}<button type="button" class="sl-btn" aria-pressed={{this.ownerAllSeats}} {{on "click" this.toggleOwnerAllSeats}}>{{if this.ownerAllSeats "Chia nhóm" "Xem toàn bộ"}}</button></div>{{/if}}{{/if}}
        <div class="sl-seats sl-seats-v3 sl-seats-compact" data-mode={{this.seatMode}}>
          {{#each this.gridRows key="number" as |s|}}
            <div class="sl-seat-tile" data-state={{s.tileState}} data-owner-state={{s.ownerState}} data-dimmed={{s.dimmed}} data-rank={{s.rank}} data-award={{s.hasAward}} data-latest={{if s.latest "yes" "no"}}>
              <button type="button" class="sl-seat sl-seat-v3" aria-label={{s.aria_label}} aria-pressed={{s.selected}} {{on "click" (fn this.chooseSeat s.number)}}>
                <strong>{{s.number}}</strong>{{#if s.excluded}}<span aria-label="Không thi đấu">⊘</span>{{/if}}{{#if s.rankBadge}}<span class="sl-seat-rank">{{s.rankBadge}}</span>{{/if}}{{#if s.hasAward}}<span class="sl-seat-award-icon" aria-label="Có giải">🏆</span>{{/if}}{{#if s.metric}}<span class="sl-seat-metric">{{s.metric}}</span>{{/if}}
              </button>
            </div>
          {{/each}}
        </div>
        <section class="sl-seat-results" data-mode={{this.seatMode}} aria-label="Chi tiết theo ô">
          <div class="sl-section-head"><h3>{{this.seatResultTitle}}</h3><div class="sl-compact-controls"><span class="sl-muted">{{this.seatResults.length}} kết quả</span>{{#if this.seatRankingMode}}<select aria-label="Số ô hiển thị" {{on "change" this.changeSeatLimit}}><option value="3" selected={{this.seatLimitSelected.v3}}>Top 3</option><option value="5" selected={{this.seatLimitSelected.v5}}>Top 5</option><option value="10" selected={{this.seatLimitSelected.v10}}>Top 10</option></select>{{/if}}</div></div>
          {{#each this.shownSeatResults key="resultKey" as |r|}}
            <button class="sl-seat-result" type="button" data-award={{r.hasAward}} {{on "click" (fn this.chooseSeat r.number)}}>
              <span class="sl-seat-result-identity">{{#if r.rankBadge}}<span class="sl-seat-result-medal">{{r.rankBadge}}</span>{{/if}}<span class="sl-seat-result-number">Ô {{r.number}}</span></span>
              <span class="sl-seat-result-info">{{#if r.displayName}}<strong>{{r.displayName}}</strong>{{/if}}{{#each r.fishSummary as |f|}}<small>{{f.species}} · {{f.label}}</small>{{/each}}{{#each r.awardLabels key="key" as |a|}}<small class="sl-seat-result-award">🏆 {{a.title}} · {{a.status}}</small>{{/each}}{{#if r.session_label}}<small>{{r.session_label}}</small>{{/if}}</span>
              <span class="sl-seat-result-value"><strong>{{if r.metric r.metric r.countLabel}}</strong>{{#if r.secondaryCount}}<small>{{r.secondaryCount}}</small>{{/if}}<span aria-hidden="true">›</span></span>
            </button>
          {{else}}<p class="sl-muted sl-seat-results-empty">Chưa có dữ liệu phù hợp.</p>{{/each}}
          {{#if this.seatListMode}}<div class="sl-seat-page-actions">{{#if this.moreSeatPageRows}}<button class="sl-btn" type="button" {{on "click" this.moreSeatPage}}>Xem thêm</button>{{/if}}{{#if this.seatPageExpanded}}<button class="sl-btn" type="button" {{on "click" this.resetSeatPage}}>Thu gọn</button>{{/if}}</div>{{else}}{{#if this.moreSeatResults}}<button class="sl-btn sl-seat-results-more" type="button" {{on "click" this.toggleSeatResults}}>{{if this.fullSeatResults "Thu gọn" "Xem tất cả"}}</button>{{/if}}{{/if}}
        </section>
        {{#if this.currentSeat}}
          <div class="sl-seat-overlay"><button type="button" class="sl-seat-shade" aria-label="Đóng bảng ô" {{on "click" this.clearSeat}}></button>
          <div class="sl-seat-detail" id={{if @preview "sorae-public-seat-detail" "sorae-seat-detail"}} role="dialog" aria-modal="true" aria-label="Ô câu" {{on "keydown" this.seatKeydown}}>
            <div class="sl-section-head"><h3>{{this.seatTitle}} {{this.currentSeat.number}}{{#unless this.seatEditorOpen}}{{#if this.display.booked}} · {{this.seatStatus}}{{/if}}{{/unless}}</h3><button class="sl-btn sl-icon-btn" type="button" aria-label="Đóng" {{on "click" this.clearSeat}}>×</button></div>
            {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
            {{#if this.sharedManagerSeat}}
              <this.sharedManagerSeat @embedded={{true}} @pondId={{this.args.managerPondId}} @programId={{this.data.id}} @programInfo={{this.managerProgramInfo}} @seat={{this.currentSeat.number}} @onChanged={{this.sharedChanged}} @onWeigh={{this.openWeigh}} @onHistory={{this.sharedHistory}} @competitionInfo={{this.selectedSeatCompetition}} />
              {{#if this.canReport}}{{#if this.lateSeatReceive}}<button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" (fn this.openWeigh this.currentSeat.number)}}>Báo cá bổ sung</button>{{/if}}{{/if}}
              <SpontaneousGifts @data={{this.data}} @seat={{this.currentSeat}} @manage={{this.showManage}} @compact={{true}} @onRefresh={{this.refreshMedia}} />
              {{#if this.canReport}}{{#unless this.countOnly}}<BulkWeight @data={{this.data}} @seat={{this.currentSeat}} @onIndividual={{this.openSeatCorrection}} @onRefresh={{this.refreshMedia}} />{{/unless}}{{/if}}
              {{#if this.canSupplementCurrentSeat}}{{#if this.lateSeatReceive}}<button type="button" class="sl-btn" {{on "click" this.toggleReceive}}>Bổ sung ô đã tham gia (không thu tiền)</button>{{/if}}{{/if}}
              {{#if this.showHistory}}<button class="sl-btn" type="button" {{on "click" this.toggleSeatHistory}}>Nhật ký cá của ô</button>{{#if this.seatHistoryOpen}}<div class="sl-seat-history">{{#each this.seatHistoryPreview key="id" as |r|}}<p>{{r.clock}} · {{r.public_angler}} · {{r.species}} · {{r.weight_label}}{{#if r.session_label}} · {{r.session_label}}{{/if}}</p>{{else}}<p>Chưa có lượt cân.</p>{{/each}}{{#if this.seatHistoryMore}}<button class="sl-btn" type="button" aria-expanded={{this.seatHistoryExpanded}} {{on "click" this.toggleSeatHistoryMore}}>{{if this.seatHistoryExpanded "Thu gọn" "Xem thêm"}}</button>{{/if}}</div>{{/if}}{{/if}}
            {{/if}}
            {{#if (if this.sharedManagerSeat this.seatEditorOpen true)}}
            {{#if this.seatEditorOpen}}
              <button type="button" class="sl-btn sl-back" {{on "click" this.backSeatEditor}}>‹ Quay lại</button>
              {{#if this.receiveOpen}}
                {{#if this.receiveSupplement}}
                <form class="sl-session-form sl-supplement-form" {{draftForm this.draftScope this.receiveKey true}} {{on "sorae-restore" this.restoreSupplement}} {{on "submit" this.saveSupplement}}>
                  <label>Tên cần thủ (tùy chọn)<input name="angler_label" maxlength="50" placeholder="Nhập tên nếu có" value={{this.receiveName}} {{on "input" (fn this.setSeatField "receiveName")}} /></label>
                  <div class="sl-time-edit"><span>Giờ nhận ô thực tế · {{if this.sessionStart this.startText "Không ghi giờ"}}</span><button type="button" class="sl-btn" aria-expanded={{this.startEdit}} {{on "click" this.editStart}}>Sửa giờ</button></div>
                  <label hidden={{if this.startEdit false true}}>Ngày, giờ thực tế (tùy chọn)<DateTime @name="session_starts_at" @value={{this.sessionStart}} @onChange={{this.setSupplementStart}} /></label>
                  <label class="sl-supplement-confirm"><input type="checkbox" name="participation_confirm" value="true" checked={{this.supplementConfirmed}} {{on "change" this.confirmParticipation}} /> <span>Nhà hồ xác nhận cần thủ đã tham gia trong thời gian quy định.</span></label>
                  <div data-sorae-draft-slot></div>
                  <div class="sl-supplement-actions">
                    <button class="sl-btn sl-primary" type="submit" value="report" disabled={{this.busy}}>Xác nhận &amp; báo cá ngay</button>
                    <button class="sl-btn" type="submit" value="save" disabled={{this.busy}}>Xác nhận bổ sung ô</button>
                  </div>
                </form>
                {{else}}<form class="sl-session-form" {{draftForm this.draftScope this.receiveKey true}} {{on "submit" this.checkIn}}>
                  <label class="sl-session-field sl-session-field-wide"><span>Tên cần thủ (công khai, tùy chọn)</span>
                    <input name="angler_label" maxlength="50" placeholder="Ví dụ: Anh Nam / Cần thủ A" value={{this.receiveName}} {{on "input" (fn this.setSeatField "receiveName")}} />
                  </label>
                  <div class="sl-time-edit"><span>Bắt đầu · {{this.startText}}</span><button type="button" class="sl-btn" {{on "click" this.editStart}}>Sửa</button></div><label hidden={{if this.startEdit false true}} class="sl-session-field"><span>Giờ Việt Nam</span><DateTime @name="session_starts_at" @value={{this.sessionStart}} @required={{true}} @onChange={{this.setSessionStart}} /></label>
                  
                  <div class="sl-header-actions">
                    <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 5)}}>5 giờ</button>
                    <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 6)}}>6 giờ</button>
                    <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 10)}}>10 giờ</button>
                    <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 12)}}>12 giờ</button>
                  </div>
                  <label>Thời lượng khác (giờ)<input type="number" min="0.25" max="168" step="0.25" value={{this.durationInput}} {{on "input" this.setDurationInput}} {{on "change" this.customHours}} /></label><div class="sl-time-edit"><strong>Hết ca · {{this.endText}}</strong><button type="button" class="sl-btn" {{on "click" this.editEnd}}>Sửa</button></div><label hidden={{if this.endEdit false true}} class="sl-session-field"><span>Giờ hết ca</span><DateTime @name="session_ends_at" @value={{this.sessionEnd}} @required={{true}} @onChange={{this.setSessionEnd}} /></label><div class="sl-session-submit-actions">
                    <button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Xác nhận nhận ô</button>
                    
                  </div>
                </form>{{/if}}{{else if this.showReservation}}<form class="sl-session-form" {{draftForm this.draftScope this.reserveKey true}} {{on "submit" this.reserveSeat}}>
                    <label class="sl-session-field"><span>Tên người đặt (riêng tư)</span><input name="reservation_name" maxlength="100" value={{this.seatDraft.reservationName}} {{on "input" (fn this.setSeatField "reservationName")}} /></label>
                    <div class="sl-quick-hours"><button type="button" class="sl-btn" data-draft-change="true" {{on "click" (fn this.reservationDay 0)}}>Hôm nay</button><button type="button" class="sl-btn" data-draft-change="true" {{on "click" (fn this.reservationDay 1)}}>Ngày mai</button></div><label class="sl-session-field"><span>Giờ đến dự kiến</span><DateTime @name="reservation_at" @value={{this.reservationDate}} @onChange={{this.changeReservation}} /></label>
                    <label class="sl-session-field sl-session-field-wide"><span>Ghi chú riêng</span><input name="reservation_note" maxlength="250" value={{this.seatDraft.reservationNote}} {{on "input" (fn this.setSeatField "reservationNote")}} /></label>
                    <div class="sl-header-actions"><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Lưu đặt trước</button></div>
                  </form>{{else if this.moveOpen}}<form class="sl-session-form" {{draftForm this.draftScope this.moveKey true}} {{on "submit" this.moveSeat}}><label>Ô đích<select name="target_seat" required><option value="">Chọn ô trống</option>{{#each this.vacantSeats key="number" as |s|}}<option value={{s.number}}>Ô {{s.number}}</option>{{/each}}</select></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Xác nhận đổi ô</button></form>{{else}}<form class="sl-session-form" {{draftForm this.draftScope this.activeSeatKey true}} {{on "submit" this.saveSession}}>
                    {{#if this.sessionEditing}}<label class="sl-session-field sl-session-field-wide"><span>Tên hiển thị</span><input name="angler_label" maxlength="50" value={{this.seatDraft.sessionName}} {{on "input" (fn this.setSeatField "sessionName")}} /></label>{{/if}}
                    {{#if this.sessionNew}}
                      <label class="sl-session-field sl-session-field-wide"><span>Ô cho ca mới</span>
                        <select name="target_seat" required>
                          <option value={{this.currentSeat.number}}>Giữ ô {{this.currentSeat.number}}</option>
                          {{#each this.vacantSeats key="number" as |s|}}<option value={{s.number}}>Ô {{s.number}}</option>{{/each}}
                        </select>
                      </label>
                    {{/if}}
                    {{#if this.sessionStartVisible}}<label class="sl-session-field"><span>Vào ca (giờ Việt Nam)</span><DateTime @name="session_starts_at" @value={{this.sessionStart}} @required={{true}} @onChange={{this.setSessionStart}} /></label>{{/if}}
                    <label class="sl-session-field"><span>Hết ca (giờ Việt Nam)</span><DateTime @name="session_ends_at" @value={{this.sessionEnd}} @required={{true}} @onChange={{this.setSessionEnd}} /></label>
                    <div class="sl-header-actions">
                      <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 5)}}>+5 giờ</button>
                      <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 6)}}>+6 giờ</button>
                      <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 10)}}>+10 giờ</button>
                      <button class="sl-btn" type="button" data-draft-change="true" {{on "click" (fn this.quickHours 12)}}>+12 giờ</button>
                    </div>
                    <label>Thời lượng khác (giờ)<input type="number" min="0.25" max="168" step="0.25" value={{this.durationInput}} {{on "input" this.setDurationInput}} {{on "change" this.customHours}} /></label>{{#if this.sessionExtending}}<p class="sl-muted">Nối ca tại đúng ô, không đổi chỗ. Mốc cộng giờ tính từ giờ hết ca hiện tại.</p>{{/if}}
                    <div class="sl-session-submit-actions"><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>{{this.sessionModeLabel}}</button></div>
                  </form>{{/if}}
            {{else}}
              {{#if this.currentSeat.public_angler}}{{#unless this.currentSeat.occupied}}<strong>{{this.currentSeat.public_angler}}</strong>{{/unless}}{{/if}}{{#if this.currentSeat.occupied}}<div class="sl-seat-person"><strong>{{if this.currentSeat.public_angler this.currentSeat.public_angler this.currentSeat.angler_label}}</strong>{{#if this.currentSeat.session_label}}<span>{{this.seatStartLabel}} – {{this.seatEndLabel}}</span><b data-session={{this.currentSeat.session_state}}>{{this.currentSeat.session_label}}</b>{{/if}}</div>{{/if}}
              {{#if this.showManage}}
                {{#if this.currentSeat.reserved}}<p class="sl-seat-person">{{this.currentSeat.reservation_name}} · {{this.currentSeat.reservation_at}}</p>{{/if}}
                {{#if this.canSupplementCurrentSeat}}<button type="button" class="sl-btn sl-primary" {{on "click" this.toggleReceive}}>{{if this.lateSeatReceive "Bổ sung ô đã tham gia" (if this.currentSeat.reserved "Nhận ô / Khách đã đến" "Nhận ô / Đang câu")}}</button>{{/if}}
                {{#if this.currentSeat.supplemented}}{{#unless this.currentSeat.occupied}}<p class="sl-seat-person">Đã xác nhận tham gia{{#if this.currentSeat.angler_label}} · {{this.currentSeat.angler_label}}{{/if}}</p>{{/unless}}{{/if}}
                <div class="sl-seat-actions">
                  {{#if this.managerUsesSeats}}<a class="sl-btn" href={{this.managerSeatPath}}>Nhận / nối / trả ô &amp; dịch vụ trong Manager</a>{{/if}}
                  {{#if this.canReport}}<button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" (fn this.openWeigh this.currentSeat.number)}}>🐟 Báo cá</button>{{/if}}
                  <SpontaneousGifts @data={{this.data}} @seat={{this.currentSeat}} @manage={{this.showManage}} @compact={{true}} @onRefresh={{this.refreshMedia}} />
                  {{#if this.canManageSeats}}
                    {{#if this.currentSeat.occupied}}
                      {{#if this.currentSeat.session_ends_at}}<button type="button" class="sl-btn" {{on "click" (fn this.openSession "extend_session")}}>◷ Nối ca</button>{{/if}}
                      <button type="button" class="sl-btn" {{on "click" (fn this.openSession "edit_session")}}>✎ Sửa thông tin</button>
                      {{#if this.currentSeat.expired}}<button type="button" class="sl-btn" {{on "click" (fn this.openSession "new_session")}}>Nhận ca mới / Đổi ô</button>{{/if}}
                      <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.checkOut this.currentSeat.number)}}>↪ Trả ô</button>
                    {{else}}
                      <button class="sl-btn" type="button" {{on "click" this.toggleReservation}}>{{if this.currentSeat.reserved "✎ Sửa đặt ô" "▣ Đặt trước ô"}}</button>
                      {{#if this.currentSeat.reserved}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.unreserveSeat}}>Hủy đặt ô</button>{{/if}}
                    {{/if}}
                    {{#if this.canMove}}<button class="sl-btn" type="button" {{on "click" this.toggleMove}}>⇄ Đổi ô</button>{{/if}}
                  {{/if}}
                </div>
              {{/if}}
              {{#if this.canReport}}{{#unless this.countOnly}}
                <BulkWeight @data={{this.data}} @seat={{this.currentSeat}} @onIndividual={{this.openSeatCorrection}} @onRefresh={{this.refreshMedia}} />
              {{/unless}}{{/if}}
              {{#if this.currentSeat.photo_url}}<a class="sl-btn" href={{this.currentSeat.photo_url}} target="_blank" rel="noopener noreferrer">📷 Xem ảnh mới nhất</a>{{/if}}
              {{#if this.showHistory}}<button class="sl-btn" type="button" {{on "click" this.toggleSeatHistory}}>Lịch sử ô câu</button>{{#if this.seatHistoryOpen}}<div class="sl-seat-history">{{#each this.seatHistoryPreview key="id" as |r|}}<p>{{r.clock}} · {{r.species}} · {{r.weight_label}}{{#if r.session_label}} · {{r.session_label}}{{/if}}</p>{{else}}<p>Chưa có lượt cân.</p>{{/each}}{{#if this.seatHistoryMore}}<button class="sl-btn" type="button" aria-expanded={{this.seatHistoryExpanded}} {{on "click" this.toggleSeatHistoryMore}}>{{if this.seatHistoryExpanded "Thu gọn" "Xem thêm"}}</button>{{/if}}{{#if this.showManage}}{{#each this.seatEvents as |e|}}{{#if e.selected}}<p>{{e.time_label}} · {{e.label}}</p>{{/if}}{{/each}}{{/if}}</div>{{/if}}{{/if}}
            {{/if}}
            {{/if}}
          </div></div>
        {{/if}}
      </section>{{/if}}

      {{#if this.showManage}}
        {{#unless this.managerUnified}}<details open data-owner-group="operations" class="sl-panel sl-management sl-management-drawer" id="sorae-management-section">
          <summary>Điều hành của chủ hồ</summary>
          <div class="sl-management-body">
            
            {{#if this.isSettling}}<section class="sl-competition-setup"><h3>🏁 Kiểm tra trước khi công bố</h3><div class="sl-competition-stats"><div><small>Cá đã báo</small><strong>{{this.data.fish_count}}</strong></div><div><small>Đủ điều kiện chung</small><strong>{{this.data.eligible_count}}</strong></div><div><small>Chờ xác nhận</small><strong>{{this.data.pending_reviews}}</strong></div></div><p class="sl-muted">Kiểm tra các hạng mục, cá chờ xác nhận và ảnh trao giải. Chỉ công bố khi đã xử lý cá chờ xác nhận.</p></section>{{/if}}
            {{#unless this.managerUnified}}{{#if this.canChangeCount}}
              <div class="sl-session-alert">
                <div class="sl-section-head"><h3>◷ Quản lý ca câu</h3><button type="button" class="sl-btn sl-icon-btn" aria-label="Chuông hết ca" title="Chuông hết ca" aria-pressed={{this.alertSound}} {{on "click" this.toggleSessionSound}}>{{if this.alertSound "🔔" "🔕"}}</button></div>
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
            {{/if}}{{/unless}}
            <div class="sl-management-links">
              {{#if this.managerUnified}}<a class="sl-btn" href={{this.managerSeatPath}}>▦ Điều hành hồ</a>{{else}}{{#if this.showSeats}}<button type="button" class="sl-btn" {{on "click" (fn this.selectOwnerPanel "seats")}}><span>▦</span>Ô và ca câu</button>{{/if}}{{/if}}
              <button type="button" class="sl-btn" {{on "click" (fn this.selectOwnerPanel "gifts")}}><span>🎁</span>Rung &amp; quà</button>
              <button type="button" class="sl-btn" {{on "click" (fn this.selectOwnerPanel "gallery")}}><span>▧</span>Logo và ảnh</button>
              {{#if this.data.can_edit}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" @onEdit}}><span>✎</span>Chỉnh sửa giải</button>{{/if}}
              {{#if this.data.can_manage_privacy}}<a class="sl-btn" href="#sorae-privacy-settings"><span>⚿</span>Quyền riêng tư</a>{{/if}}
              <a class="sl-btn" href="#sorae-change-log"><span>↶</span>Lịch sử sửa</a>
            </div>
            {{#if this.data.can_manage_privacy}}<div id="sorae-privacy-settings"><Privacy @item={{this.data}} @onRefresh={{this.refreshPrivacy}} /></div>{{/if}}
            {{#if this.isOpen}}<button type="button" class="sl-btn sl-danger-action" disabled={{this.busy}} {{on "click" (fn this.transition "cancelled")}}>Hủy giải</button>{{/if}}
          </div>
        </details>{{else}}{{#if this.isSettling}}<section data-owner-group="operations" class="sl-panel"><h3>🏁 Kiểm tra trước khi công bố</h3><p>Cá đã báo: {{this.data.fish_count}} · Đủ điều kiện: {{this.data.eligible_count}} · Chờ xác nhận: {{this.data.pending_reviews}}</p></section>{{/if}}{{#if this.isOpen}}<section data-owner-group="operations" class="sl-panel"><button type="button" class="sl-btn sl-danger-action" disabled={{this.busy}} {{on "click" (fn this.transition "cancelled")}}>Hủy giải</button></section>{{/if}}{{/unless}}
      {{/if}}

      {{#if this.data.competition}}
      {{#if this.showGiftSection}}
        <div class="sl049-gift-group" data-owner-group="gifts"><Gifts @preview={{@preview}} @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} /></div>
        <section data-owner-group="gifts" class="sl-panel" data-tv-section="awards"><SpontaneousGifts @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} /></section>
      {{/if}}
      {{/if}}
      {{#unless this.showManage}}{{#if this.showRanking}}<div data-owner-group="ranking" class="sl052-public-tabs">{{#each this.publicRankOptions key="key" as |t|}}<button type="button" class="sl-btn" aria-pressed={{t.active}} {{on "click" (fn this.selectPublicRank t.key)}}>{{t.label}}</button>{{/each}}</div>{{/if}}{{/unless}}
      {{#if this.showRanking}}{{#if this.showMost}}
        <section data-owner-group="ranking" data-public-rank-kind="count" class="sl-panel" id={{if @preview "sorae-public-count-ranking-section" "sorae-count-ranking-section"}} data-tv-section="ranking">
          <div class="sl-section-head"><h2>🏅 {{if this.data.points_ranking "Xếp hạng điểm quy đổi" "Xếp hạng số cá đủ điều kiện"}}</h2><span class="sl-muted">{{if this.isFinished "Theo nhật ký" "Tạm thời"}}</span></div>
          <div class="sl-rank-toolbar"><span class="sl-muted">{{this.countRankView.total}} kết quả</span><div class="sl-compact-controls"><select aria-label="Số hạng hiển thị" {{on "change" (fn this.changeRankLimit this.countRankView.key)}}><option value="3" selected={{this.countRankView.selected.v3}}>Top 3</option><option value="5" selected={{this.countRankView.selected.v5}}>Top 5</option><option value="10" selected={{this.countRankView.selected.v10}}>Top 10</option></select><button type="button" class="sl-btn" aria-expanded={{if this.countRankView.collapsed false true}} {{on "click" (fn this.toggleRank this.countRankView.key)}}>{{if this.countRankView.collapsed "Mở" "Thu gọn"}}</button></div></div>{{#unless this.countRankView.collapsed}}          <div class="sl-table-wrap">
            <table class="sl-table sl-rank-responsive">
              <thead><tr><th>Hạng</th><th>Ô câu</th><th>{{if this.data.points_ranking "Điểm / cá" "Số cá"}}</th><th>Thời gian</th></tr></thead>
              <tbody>{{#each this.countRankView.rows as |r|}}<tr data-rank={{r.rank}} data-latest={{r.latest}}>
      <td class="sl-rank-position"><span class="sl-ranking-medal">{{r.rankLabel}}</span></td>
      <td class="sl-rank-person"><span class="sl-rank-seatline"><strong>Ô {{r.seat}}</strong>{{#if r.rankCa}}<span class="sl-rank-ca">{{r.rankCa}}</span>{{/if}}</span>{{#if r.public_angler}}<small class="sl-rank-name">{{r.public_angler}}</small>{{/if}}{{#if r.latest}}<small class="sl-latest-chip">{{r.latestLabel}}</small>{{/if}}</td>
      <td class="sl-rank-metric">{{#if this.data.points_ranking}}<strong>{{r.score}} điểm</strong><small>{{r.fish_count}} con</small>{{#if r.speciesCountLabel}}<small class="sl-score-species">{{r.speciesCountLabel}}</small>{{/if}}{{else}}<strong>{{r.fish_count}} con</strong>{{/if}}</td>
      <td class="sl-rank-timing" data-has-time={{if r.rankSessionTime "true" "false"}}>{{#if r.rankSessionTime}}<small>◷ {{r.rankSessionTime}}</small>{{/if}}</td></tr>{{else}}<tr class="sl-rank-empty"><td colspan="4">Chưa có cá đủ điều kiện.</td></tr>{{/each}}</tbody></table>
          </div>
{{#if this.countRankView.more}}<button type="button" class="sl-btn" {{on "click" (fn this.toggleRankAll this.countRankView.key)}}>{{if this.countRankView.all "Thu gọn danh sách" "Xem tất cả"}}</button>{{/if}}{{/unless}}
          <p class="sl-muted">Theo tiêu chí hạng mục Nhiều cá đầu tiên (nếu có), nếu không theo điều kiện chung. Người nhận giải có thể khác hạng 1 nếu mỗi lượt câu chỉ nhận một giải.</p>
        </section>
      {{/if}}
      {{/if}}
      <div class="sl-results-grid" data-owner-results="true" data-tv-section="ranking">
        {{#if this.showWeightRanking}}
        <section data-owner-group="ranking" data-public-rank-kind="weight" class="sl-panel sl-ranking-panel" id={{if @preview "sorae-public-ranking-section" "sorae-ranking-section"}}>
          <div class="sl-section-head"><h2>🏅 {{this.rankingTitle}}</h2><span class="sl-muted">{{if this.isFinished "Chính thức" "Tạm thời"}}</span></div>
          {{#if this.multiRanking}}<div class="sl-category-rank-grid">{{#each this.categoryRankViews key="key" as |group|}}<article class="sl-category-rank-card"><h3>{{group.title}}</h3><div class="sl-rank-toolbar"><span class="sl-muted">{{group.total}} kết quả</span><div class="sl-compact-controls"><select aria-label="Số hạng hiển thị" {{on "change" (fn this.changeRankLimit group.key)}}><option value="3" selected={{group.selected.v3}}>Top 3</option><option value="5" selected={{group.selected.v5}}>Top 5</option><option value="10" selected={{group.selected.v10}}>Top 10</option></select><button type="button" class="sl-btn" aria-expanded={{if group.collapsed false true}} {{on "click" (fn this.toggleRank group.key)}}>{{if group.collapsed "Mở" "Thu gọn"}}</button></div></div>{{#unless group.collapsed}}<div class="sl-table-wrap"><table class="sl-table sl-rank-responsive"><thead><tr><th>Hạng</th><th>Ô câu</th><th>Trọng lượng</th><th>Thời gian</th></tr></thead><tbody>{{#each group.rows as |r|}}<tr data-rank={{r.rank}} data-latest={{r.latest}}>
      <td class="sl-rank-position"><span class="sl-ranking-medal">{{r.rankLabel}}</span></td>
      <td class="sl-rank-person"><span class="sl-rank-seatline"><strong>Ô {{r.seat}}</strong>{{#if r.rankCa}}<span class="sl-rank-ca">{{r.rankCa}}</span>{{/if}}</span>{{#if r.public_angler}}<small class="sl-rank-name">{{r.public_angler}}</small>{{/if}}{{#if r.latest}}<small class="sl-latest-chip">{{r.latestLabel}}</small>{{/if}}</td>
      <td class="sl-rank-metric"><strong>{{r.weight_label}}</strong></td>
      <td class="sl-rank-timing" data-has-time={{if r.rankSessionTime "true" (if r.clock "true" "false")}}>{{#if r.rankSessionTime}}<small>◷ {{r.rankSessionTime}}</small>{{/if}}{{#if r.clock}}<small>Giờ cân: {{r.clock}}</small>{{/if}}</td></tr>{{else}}<tr class="sl-rank-empty"><td colspan="4">Chưa có kết quả.</td></tr>{{/each}}</tbody></table></div>{{#if group.more}}<button type="button" class="sl-btn" {{on "click" (fn this.toggleRankAll group.key)}}>{{if group.all "Thu gọn danh sách" "Xem tất cả"}}</button>{{/if}}{{/unless}}</article>{{/each}}</div>{{else}}<p class="sl-muted">{{this.eligibleText}}</p><div class="sl-rank-toolbar"><span class="sl-muted">{{this.weightRankView.total}} kết quả</span><div class="sl-compact-controls"><select aria-label="Số hạng hiển thị" {{on "change" (fn this.changeRankLimit this.weightRankView.key)}}><option value="3" selected={{this.weightRankView.selected.v3}}>Top 3</option><option value="5" selected={{this.weightRankView.selected.v5}}>Top 5</option><option value="10" selected={{this.weightRankView.selected.v10}}>Top 10</option></select><button type="button" class="sl-btn" aria-expanded={{if this.weightRankView.collapsed false true}} {{on "click" (fn this.toggleRank this.weightRankView.key)}}>{{if this.weightRankView.collapsed "Mở" "Thu gọn"}}</button></div></div>{{#unless this.weightRankView.collapsed}}
          <div class="sl-table-wrap">
            <table class="sl-table sl-rank-responsive"><thead><tr><th>Hạng</th><th>Ô câu</th><th>Trọng lượng</th><th>Thời gian</th></tr></thead><tbody>{{#each this.weightRankView.rows as |r|}}<tr data-rank={{r.rank}} data-latest={{r.latest}}>
      <td class="sl-rank-position"><span class="sl-ranking-medal">{{r.rankLabel}}</span></td>
      <td class="sl-rank-person"><span class="sl-rank-seatline"><strong>Ô {{r.seat}}</strong>{{#if r.rankCa}}<span class="sl-rank-ca">{{r.rankCa}}</span>{{/if}}</span>{{#if r.public_angler}}<small class="sl-rank-name">{{r.public_angler}}</small>{{/if}}{{#if r.latest}}<small class="sl-latest-chip">{{r.latestLabel}}</small>{{/if}}</td>
      <td class="sl-rank-metric"><strong>{{r.weight_label}}</strong></td>
      <td class="sl-rank-timing" data-has-time={{if r.rankSessionTime "true" (if r.clock "true" "false")}}>{{#if r.rankSessionTime}}<small>◷ {{r.rankSessionTime}}</small>{{/if}}{{#if r.clock}}<small>Giờ cân: {{r.clock}}</small>{{/if}}</td></tr>{{else}}<tr class="sl-rank-empty"><td colspan="4">Chưa có lượt cân hợp lệ.</td></tr>{{/each}}</tbody></table>
          </div>
          {{#if this.weightRankView.more}}<button type="button" class="sl-btn" {{on "click" (fn this.toggleRankAll this.weightRankView.key)}}>{{if this.weightRankView.all "Thu gọn danh sách" "Xem tất cả"}}</button>{{/if}}{{/unless}}{{/if}}
        </section>
        {{/if}}
        {{#if this.showHistory}}<section data-owner-group="history" class="sl-panel sl-history-panel" id={{if @preview "sorae-public-history-section" "sorae-history-section"}}>
          <div class="sl-section-head"><h2>🐟 {{this.selectedSeatLabel}}</h2><div class="sl-header-actions">{{#if this.canRequalify}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.requalify}}>Xét lại điều kiện</button>{{/if}}{{#if this.activeSeat}}<button class="sl-btn" type="button" {{on "click" this.clearSeat}}>Tất cả</button>{{/if}}</div></div>
          {{#if this.repairMessage}}<p role="status" class="sl-verified">{{this.repairMessage}}</p>{{/if}}
          {{#if this.correction}}
            <form class="sorae-correction-form" {{draftForm this.draftScope this.correctionKey true}} {{on "submit" this.saveCorrection}}>
              <h3>{{if this.correction.addingWeight "Bổ sung cân riêng" "Đính chính lượt cân"}} #{{this.correction.id}}</h3>
              {{#if this.correction.addingWeight}}<p class="sl-muted">Cập nhật con cá đã báo, không cộng thêm đầu cá. Giữ giờ lên cá thực tế; nếu thuộc lượt cân tổng, hệ thống sẽ trừ phần cân riêng khỏi phần chưa phân bổ.</p>{{/if}}
              <div class="sorae-correction-grid">
                <label>Ô câu<input name="seat" type="number" min="1" max={{this.data.capacity}} required value={{this.correction.seat}} {{on "input" (fn this.setCorrectionField "seat")}} /></label>
                {{#unless this.countOnly}}<label>Trọng lượng (kg)<input name="weight_kg" type="number" min="0.001" max="1000" step="0.001" required={{if this.correction.addingWeight true this.weightRequired}} value={{this.correction.weight_kg}} {{on "input" (fn this.setCorrectionField "weight_kg")}} /></label>{{/unless}}
                <label>Loại cá<input name="species" list="sorae-correction-species" required maxlength="80" value={{this.correction.species}} {{on "input" (fn this.setCorrectionField "species")}} /></label>
                <datalist id="sorae-correction-species">{{#each this.speciesOptions as |name|}}<option value={{name}}></option>{{/each}}</datalist>
                <label>Giờ ghi nhận / cân<DateTime @name="weighed_at" @value={{this.correction.weighed_local}} @required={{true}} @onChange={{fn this.setCorrectionField "weighed_local"}} /></label>
                <label>Giờ lên cá{{#if this.correction.catch_time_confirmed}} (bỏ trống để giữ xác nhận đúng giờ){{/if}}<DateTime @name="caught_at" @value={{this.correction.caught_local}} @required={{if this.correction.catch_time_confirmed false true}} @onChange={{fn this.setCorrectionField "caught_local"}} /></label>
              </div>
              <label>Ghi chú công khai<input name="weigh_note" maxlength="250" value={{this.correction.weigh_note}} {{on "input" (fn this.setCorrectionField "weigh_note")}} /></label>
              <label>Lý do đính chính<input name="reason" minlength="3" maxlength="200" required /></label>
              <details class="sl-correction-photos">
                <summary>📷 Ảnh minh chứng (tùy chọn)</summary>
                <div class="sl-photo-chooser">
                  <label class="sl-photo-pick">📷 Chụp ảnh<input id="sorae-correction-camera" type="file" accept="image/*" capture="environment" disabled={{this.busy}} {{on "change" this.chooseCorrectionPhoto}} /></label>
                  <label class="sl-photo-pick">Chọn ảnh từ máy<input id="sorae-correction-library" type="file" accept="image/*" disabled={{this.busy}} {{on "change" this.chooseCorrectionPhoto}} /></label>
                </div>
                {{#if this.correctionPhotoBusy}}<p role="status">Đang xử lý ảnh…</p>{{/if}}
                {{#if this.correctionPhotoError}}<p class="sl-warning" role="alert">{{this.correctionPhotoError}}</p>{{/if}}
                {{#if this.correctionPhoto}}<div class="sl-photo-preview"><img src={{this.correctionPhoto}} alt="Ảnh mới sẽ lưu" /><span>Ảnh mới sẽ thay ảnh hiện tại.</span></div>{{else}}{{#if this.correction.photo_url}}<div class="sl-photo-preview"><img src={{this.correction.photo_url}} alt="Ảnh hiện tại" /><span>Ảnh hiện tại được giữ nếu không chọn ảnh mới.</span></div>{{/if}}{{/if}}
                {{#if this.correctionPhoto}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.clearCorrectionPhoto}}>Bỏ ảnh mới</button>{{/if}}
                {{#if this.correctionPhotoError}}<button class="sl-btn" type="button" {{on "click" this.clearCorrectionPhoto}}>Bỏ ảnh lỗi</button>{{/if}}
              </details>
              {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
              <div class="sl-header-actions"><button class="sl-btn sl-primary" type="submit" disabled={{this.correctionBusy}}>Lưu đính chính</button><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.closeCorrection}}>Bỏ qua</button></div>
              <p class="sl-muted">Không tạo lượt cá mới. Bảng xếp hạng được tính lại theo kết quả đã sửa.</p>
            </form>
          {{/if}}
          {{#each this.bulkPreview key="id" as |g|}}
            <div class="sl-bulk-group"><span><strong>⚖ Ô {{g.seat}} · Cân tổng {{g.fish_count}} con · {{g.weightLabel}}</strong><small>{{g.time_label}} · Phần chưa phân bổ {{g.residualLabel}} (không cộng thêm đầu cá)</small></span></div>
          {{/each}}
          {{#if this.moreBulk}}<button class="sl-btn" type="button" {{on "click" this.toggleBulk}}>{{if this.bulkExpanded "Thu gọn cân tổng" "Xem thêm cân tổng"}}</button>{{/if}}
          <div class="sl-journal-tools">
            <div class="sl-journal-summary"><span>{{this.history.length}} lượt gần nhất</span>{{#if this.display.fish_count}}<span>⚖ {{this.journalWeighed}} đã cân riêng</span><span>🐟 {{this.journalUnweighed}} chưa cân riêng</span><span>{{this.journalVoided}} đã hủy</span>{{/if}}</div>
            <button class="sl-btn" type="button" aria-expanded={{if this.historyCollapsed false true}} {{on "click" this.toggleJournal}}>{{if this.historyCollapsed "Mở nhật ký" "Thu gọn"}}</button>
          </div>
          {{#unless this.historyCollapsed}}
          <div class="sl-journal-filters"><label>Ô câu<select aria-label="Lọc ô câu" {{on "change" (fn this.changeJournal "historySeat")}}><option value="" selected={{this.journalAllSeats}}>Tất cả ô</option>{{#each this.journalSeats as |entry|}}<option value={{entry.n}} selected={{entry.selected}}>Ô {{entry.n}}</option>{{/each}}</select></label>
          <label>Trạng thái<select aria-label="Lọc trạng thái cân" {{on "change" (fn this.changeJournal "historyStatus")}}><option value="" selected={{this.journalStatusSelected.all}}>Tất cả</option><option value="weighed" selected={{this.journalStatusSelected.weighed}}>Đã cân riêng</option><option value="unweighed" selected={{this.journalStatusSelected.unweighed}}>Chưa cân riêng</option><option value="voided" selected={{this.journalStatusSelected.voided}}>Đã hủy</option></select></label>
          <label>Số lượt / trang<select aria-label="Số lượt mỗi trang" {{on "change" (fn this.changeJournal "historyLimit")}}><option value="5" selected={{this.journalLimitSelected.v5}}>5 lượt</option><option value="10" selected={{this.journalLimitSelected.v10}}>10 lượt</option><option value="20" selected={{this.journalLimitSelected.v20}}>20 lượt</option></select></label></div>
          <div class="sl-history sl-journal-v38 sl-journal-v44">
            {{#each this.displayHistory key="id" as |r|}}
              {{#unless this.showManage}}<details class="sl-public-fish-row sl-public-fish-v47" data-latest={{r.latest}}><summary>{{#if r.photo_url}}<img class="sl-public-fish-thumb" src={{r.photo_url}} alt="" loading="lazy" />{{/if}}<span class="sl-public-fish-title"><strong>{{#if r.seat}}Ô {{r.seat}}{{/if}}</strong>{{#if r.displaySpecies}}<small>{{r.displaySpecies}}</small>{{/if}}{{#if r.latest}}<small class="sl-latest-chip">{{r.latestLabel}}</small>{{/if}}</span><strong class="sl-public-fish-metric">{{r.weight_label}}</strong><span class="sl-public-fish-meta">{{#if r.clock}}<small>{{r.clock}}</small>{{/if}}<small class="sl-journal-status" data-tone={{r.statusTone}}>{{r.statusText}}</small><span class="sl-public-chevron" aria-hidden="true"></span></span></summary><div class="sl-public-fish-detail">{{#if r.public_angler}}<strong>{{r.public_angler}}</strong>{{/if}}{{#if r.session_label}}<small>{{r.session_label}}</small>{{/if}}{{#if r.catch_time_confirmed}}<small>Cá lên đúng giờ (nhà hồ xác nhận)</small>{{else}}{{#if r.caught_clock}}<small>Lên cá {{r.caught_clock}}</small>{{/if}}{{/if}}{{#if r.countStatus}}<small>{{r.countStatus}}</small>{{/if}}{{#if r.score}}<small>{{r.score}} điểm</small>{{/if}}{{#if r.weigh_note}}<span>{{r.weigh_note}}</span>{{/if}}{{#if r.photo_url}}<a href={{r.photo_url}} target="_blank" rel="noopener noreferrer"><img src={{r.photo_url}} alt="Ảnh xác nhận lượt cá" loading="lazy" /></a>{{/if}}</div></details>{{else}}
              <article class="sl-history-item sl-owner-fish-v47" data-photo={{if r.photo_url "yes" "no"}} data-latest={{r.latest}} data-voided={{r.voided}}>
                {{#if r.photo_url}}
                  <a href={{r.photo_url}} target="_blank" rel="noopener noreferrer"><img src={{r.photo_url}} alt="Ảnh xác nhận lượt cân" loading="lazy" /></a>
                {{/if}}
                <div class="sl-journal-identity">
                  <div class="sl-history-title"><strong>Ô {{r.seat}}{{#if r.public_angler}} · {{r.public_angler}}{{/if}}{{#if r.session_label}}<small class="sl-session-label">{{r.session_label}}</small>{{/if}}</strong>{{#if r.latest}}<small class="sl-latest-chip">{{r.latestLabel}}</small>{{/if}}</div>
                  <span class="sl-history-meta">{{#if r.displaySpecies}}{{r.displaySpecies}} · {{/if}}{{#if r.catch_time_confirmed}}Cá lên đúng giờ (nhà hồ xác nhận){{else}}Lên cá {{r.caught_clock}}{{/if}}{{#if r.has_weight}} · Cân {{r.clock}}{{else}} · Ghi nhận {{r.clock}}{{/if}}</span>{{#if this.showManage}}{{#if r.catch_window_label}}<small class="sl-muted">Khung giờ xác nhận: {{r.catch_window_label}}</small>{{/if}}{{/if}}{{#if r.weigh_note}}<span class="sl-weigh-note">{{r.weigh_note}}</span>{{/if}}
                </div><div class="sl-journal-metric"><strong>{{r.weight_label}}</strong></div><div class="sl-journal-eligibility">
                  <small class="sl-journal-status" data-tone={{r.statusTone}}>{{r.statusText}}</small>{{#if r.score}}<small>{{r.score}} điểm</small>{{/if}}
                  {{#if r.countStatus}}<small class="sl-journal-status" data-tone={{r.countTone}}>{{r.countStatus}}</small>{{/if}}
                  {{#if r.in_bulk_weight}}<small class="sl-muted">Thuộc lượt cân tổng; muốn hủy cá cần hủy cân tổng trước.</small>{{/if}}
                </div><div class="sl-journal-actions">
                  {{#if r.can_correct}}<button type="button" class="sl-text-btn sl-edit-fish" disabled={{this.busy}} {{on "click" (fn this.openCorrection r)}}>{{if r.canAddWeight "Bổ sung cân" "Đính chính"}}</button>{{/if}}
                  {{#if r.canReview}}<button class="sl-text-btn sl-review-fish" type="button" disabled={{this.busy}} {{on "click" (fn this.toggleReview r)}}>{{r.reviewLabel}}</button>{{/if}}
                  {{#if r.can_void}}<button type="button" class="sl-text-btn sl-void-fish" disabled={{this.busy}} {{on "click" (fn this.voidWeighing r.id)}}>Hủy báo cá</button>{{/if}}
                </div>
                {{#if r.reviewOpen}}{{#if r.canReview}}<form class="sl-review-form sl-competition-form" data-sorae-draft="normal" {{on "submit" (fn this.saveReview r.id)}}><strong>{{this.reviewTitle}}</strong><label>Lý do<input name="reason" value={{this.reviewReason}} maxlength="200" {{on "input" this.changeReviewReason}} placeholder="Nhập lý do (ít nhất 3 ký tự)" /></label><button class="sl-btn sl-primary" disabled={{this.reviewDisabled}} type="submit">Lưu</button><button class="sl-btn" type="button" {{on "click" this.cancelReview}}>Hủy</button></form>{{/if}}{{/if}}
              </article>{{/unless}}
            {{else}}
              <p class="sl-muted">Không có lượt cá phù hợp.</p>
            {{/each}}
          </div>
          <div class="sl-journal-pager"><button class="sl-btn" type="button" disabled={{if this.journalPrev false true}} {{on "click" (fn this.pageJournal -1)}}>‹ Trước</button><span>Trang {{this.currentHistoryPage}} / {{this.historyPages}} · {{this.filteredHistory.length}} lượt</span><button class="sl-btn" type="button" disabled={{if this.journalNext false true}} {{on "click" (fn this.pageJournal 1)}}>Sau ›</button></div>
          {{/unless}}
        </section>{{/if}}
      </div>

      {{#if this.showManage}}
        <section data-owner-group="operations" class="sl-panel sl054-logs" id="sorae-change-log"><h2>↶ Nhật ký quản lý</h2><ChangeLog @entries={{this.seatEvents}} @seatEvents={{true}} /><ChangeLog @entries={{this.data.change_logs}} /></section>
      {{/if}}


      <div data-owner-group="gallery" id={{if @preview "sorae-public-award-media" "sorae-award-media"}} data-tv-section="gallery">{{#if this.tv}}{{#if this.canShare}}<TournamentQR @path={{this.sharePath}} @always={{true}} @live={{true}} />{{/if}}{{/if}}<TournamentMedia @data={{this.data}} @manage={{this.showManage}} @onRefresh={{this.refreshMedia}} @live={{true}} @tv={{this.tv}} /></div>
      {{#unless this.tv}}
        <div data-owner-group="info" class="sl-info-grid" id={{if @preview "sorae-public-info-section" "sorae-info-section"}}>
          
          {{#if this.display.rules}}<section class="sl-panel"><h2>▤ Điều lệ giải</h2><RulesContent @plain={{this.data.rules}} @blocks={{this.data.rules_blocks}} @html={{this.data.rules_html}} />{{#if this.display.awards}}{{#if this.hasPrizes}}<h3>Giải thưởng khác</h3><RulesContent @plain={{this.data.prizes}} @html={{this.data.prizes_html}} />{{/if}}{{/if}}</section>{{/if}}
        </div>
      {{/unless}}
      {{#unless this.managerUnified}}{{#if this.canReport}}
        <button type="button" class="sl-fab" id="sorae-report-fab" disabled={{this.busy}} {{on "click" (fn this.openWeigh 0)}}>+ Báo cá / Cân cá</button>
      {{/if}}{{/unless}}
      {{/unless}}
      {{#if @finalWeight}}<div class="sl-modal-backdrop"><section class="sl-modal" role="dialog" aria-modal="true" aria-label="Cân cá cuối giải"><div class="sl-section-head"><h2>⚖ Cân cá · Ô {{@initialSeat}}</h2><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" @onWeighClose}}>×</button></div>{{#if this.error}}<p class="sl-warning">{{this.error}}</p>{{/if}}{{#if this.correction}}<form class="sorae-correction-form" {{draftForm this.draftScope this.correctionKey true}} {{on "submit" this.saveCorrection}}>
              <h3>{{if this.correction.addingWeight "Bổ sung cân riêng" "Đính chính lượt cân"}} #{{this.correction.id}}</h3>
              {{#if this.correction.addingWeight}}<p class="sl-muted">Cập nhật con cá đã báo, không cộng thêm đầu cá. Giữ giờ lên cá thực tế; nếu thuộc lượt cân tổng, hệ thống sẽ trừ phần cân riêng khỏi phần chưa phân bổ.</p>{{/if}}
              <div class="sorae-correction-grid">
                <label>Ô câu<input name="seat" type="number" min="1" max={{this.data.capacity}} required value={{this.correction.seat}} {{on "input" (fn this.setCorrectionField "seat")}} /></label>
                {{#unless this.countOnly}}<label>Trọng lượng (kg)<input name="weight_kg" type="number" min="0.001" max="1000" step="0.001" required={{if this.correction.addingWeight true this.weightRequired}} value={{this.correction.weight_kg}} {{on "input" (fn this.setCorrectionField "weight_kg")}} /></label>{{/unless}}
                <label>Loại cá<input name="species" list="sorae-correction-species" required maxlength="80" value={{this.correction.species}} {{on "input" (fn this.setCorrectionField "species")}} /></label>
                <datalist id="sorae-correction-species">{{#each this.speciesOptions as |name|}}<option value={{name}}></option>{{/each}}</datalist>
                <label>Giờ ghi nhận / cân<DateTime @name="weighed_at" @value={{this.correction.weighed_local}} @required={{true}} @onChange={{fn this.setCorrectionField "weighed_local"}} /></label>
                <label>Giờ lên cá{{#if this.correction.catch_time_confirmed}} (bỏ trống để giữ xác nhận đúng giờ){{/if}}<DateTime @name="caught_at" @value={{this.correction.caught_local}} @required={{if this.correction.catch_time_confirmed false true}} @onChange={{fn this.setCorrectionField "caught_local"}} /></label>
              </div>
              <label>Ghi chú công khai<input name="weigh_note" maxlength="250" value={{this.correction.weigh_note}} {{on "input" (fn this.setCorrectionField "weigh_note")}} /></label>
              <label>Lý do đính chính<input name="reason" minlength="3" maxlength="200" required /></label>
              <details class="sl-correction-photos">
                <summary>📷 Ảnh minh chứng (tùy chọn)</summary>
                <div class="sl-photo-chooser">
                  <label class="sl-photo-pick">📷 Chụp ảnh<input id="sorae-correction-camera" type="file" accept="image/*" capture="environment" disabled={{this.busy}} {{on "change" this.chooseCorrectionPhoto}} /></label>
                  <label class="sl-photo-pick">Chọn ảnh từ máy<input id="sorae-correction-library" type="file" accept="image/*" disabled={{this.busy}} {{on "change" this.chooseCorrectionPhoto}} /></label>
                </div>
                {{#if this.correctionPhotoBusy}}<p role="status">Đang xử lý ảnh…</p>{{/if}}
                {{#if this.correctionPhotoError}}<p class="sl-warning" role="alert">{{this.correctionPhotoError}}</p>{{/if}}
                {{#if this.correctionPhoto}}<div class="sl-photo-preview"><img src={{this.correctionPhoto}} alt="Ảnh mới sẽ lưu" /><span>Ảnh mới sẽ thay ảnh hiện tại.</span></div>{{else}}{{#if this.correction.photo_url}}<div class="sl-photo-preview"><img src={{this.correction.photo_url}} alt="Ảnh hiện tại" /><span>Ảnh hiện tại được giữ nếu không chọn ảnh mới.</span></div>{{/if}}{{/if}}
                {{#if this.correctionPhoto}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.clearCorrectionPhoto}}>Bỏ ảnh mới</button>{{/if}}
                {{#if this.correctionPhotoError}}<button class="sl-btn" type="button" {{on "click" this.clearCorrectionPhoto}}>Bỏ ảnh lỗi</button>{{/if}}
              </details>
              {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
              <div class="sl-header-actions"><button class="sl-btn sl-primary" type="submit" disabled={{this.correctionBusy}}>Lưu đính chính</button><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.closeCorrection}}>Bỏ qua</button></div>
              <p class="sl-muted">Không tạo lượt cá mới. Bảng xếp hạng được tính lại theo kết quả đã sửa.</p>
            </form>{{else}}{{#unless this.countOnly}}<BulkWeight @data={{this.data}} @seat={{this.finalWeightSeat}} @onIndividual={{this.openCorrection}} @onRefresh={{this.refreshMedia}} />{{else}}<p>Giải chỉ tính số cá.</p>{{/unless}}{{/if}}</section></div>{{/if}}
      {{#if this.showWeigh}}
        <div class="sl-modal-backdrop">
          <section class="sl-modal sl-weigh-modal" role="dialog" aria-modal="true" aria-labelledby="sorae-weigh-title" {{on "keydown" this.modalKeydown}}>
            <div class="sl-section-head"><h2 id="sorae-weigh-title">{{if this.lateReport "Báo cá bổ sung" "Báo cá / Cân cá"}}</h2><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.closeWeigh}} aria-label="Đóng">×</button></div>
            {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
            <form class={{if this.lateReport "sl-weight-form sl-late-report" "sl-weight-form"}} {{draftForm this.draftScope this.weighDraftKey true}} {{on "sorae-restore" this.restoreWeighDraft}} {{on "submit" this.saveWeighing}}><input type="hidden" name="request_key" value={{this.weighKey}} /><fieldset disabled={{this.weighLocked}}>
              
              {{#if this.confirmationRequired}}<div class="sl055-settling">⏳ Đã hết giờ thi đấu · Đang tổng kết</div>{{/if}}<div class="sl055-event-name">🏆 {{this.data.title}}{{#if this.quickSeat.displayName}} · {{this.quickSeat.displayName}}{{/if}}</div>
              <div class="sl-weigh-fields">
                <label>Ô số
                  <select id="sorae-weigh-seat" name="seat" required value={{this.draftSeat}} {{on "change" this.setWeighSeat}}>
                    <option value="">Chọn ô câu</option>
                    {{#each this.weighOptions key="number" as |s|}}<option value={{s.number}} selected={{s.initial}}>{{s.label}}</option>{{/each}}
                  </select>
                </label>
                {{#if this.canQuickReceive}}
                  <div class="sl-quick-receive">
                    <p>{{#if this.lateReport}}Ô {{this.draftSeat}} chưa nhận. Có thể bổ sung cùng lúc báo cá.{{else}}Ô {{this.draftSeat}} chưa nhận. Có thể nhận ô cùng lúc lưu cá.{{/if}}</p>
                    <button class="sl-btn" type="button" aria-expanded={{this.quickReceive}} {{on "click" this.toggleQuickReceive}}>{{if this.lateReport (if this.quickReceive "Bỏ bổ sung ô" "+ Bổ sung ô") (if this.quickReceive "Bỏ nhận ô nhanh" "+ Nhận ô nhanh")}}</button>
                    {{#if this.quickReceive}}
                      <input type="hidden" name="quick_receive" value="true" />
                      <label>Tên cần thủ (tùy chọn)<input name="quick_name" maxlength="50" value={{this.quickName}} {{on "input" (fn this.setQuickField "quickName")}} /></label>
                      {{#if this.lateReport}}
                        <label>Giờ nhận ô thực tế (tùy chọn)<DateTime @name="quick_start" @value={{this.quickStart}} @onChange={{fn this.setQuickField "quickStart"}} /></label>
                        <label class="sorae-late-confirm"><input type="checkbox" name="quick_participation_confirm" value="true" checked={{this.quickSupplementConfirmed}} {{on "change" this.confirmQuickParticipation}} /> <span>Xác nhận cần thủ đã tham gia đúng giờ.</span></label>
                      {{else}}<label>Giờ nhận ô thực tế<DateTime @name="quick_start" @value={{this.quickStart}} @required={{true}} @onChange={{fn this.setQuickField "quickStart"}} /></label>
                      <div class="sl-quick-hours"><button class="sl-btn" type="button" {{on "click" (fn this.quickReceiveHours 5)}}>5 giờ</button><button class="sl-btn" type="button" {{on "click" (fn this.quickReceiveHours 6)}}>6 giờ</button><button class="sl-btn" type="button" {{on "click" (fn this.quickReceiveHours 10)}}>10 giờ</button><button class="sl-btn" type="button" {{on "click" (fn this.quickReceiveHours 12)}}>12 giờ</button></div>
                      <label>Giờ hết ca (tùy chọn)<DateTime @name="quick_end" @value={{this.quickEnd}} @onChange={{fn this.setQuickField "quickEnd"}} /></label>
                      <small>Nhận ô và cá được lưu cùng nhau khi xác nhận. Không tự kéo dài thời gian thi đấu.</small>{{/if}}
                    {{/if}}
                  </div>
                {{/if}}
              <label class="sl-weigh-species">🐟 Loại cá<select name={{if this.speciesIsCustom "species_choice" "species"}} value={{this.reportSpeciesChoice}} {{on "change" this.chooseReportSpecies}}><option value="">Chưa ghi loại / loại khác</option>{{#each this.speciesOptions as |name|}}<option value={{name}}>{{name}}</option>{{/each}}<option value="__custom__">Nhập loại cá khác…</option></select></label>
              {{#if this.speciesIsCustom}}<label>Tên loại cá<input name="species" maxlength="80" value={{this.weighSpecies}} {{on "input" this.setSpecies}} placeholder="Nhập tên cá" /></label>{{/if}}
                {{#if this.canBatch}}<div class="sl-fish-quantity"><label for="sorae-fish-quantity">Số cá</label><div><button type="button" class="sl-btn" aria-label="Giảm số cá" {{on "click" (fn this.adjustFishQuantity -1)}}>−</button><input id="sorae-fish-quantity" name="fish_quantity" type="number" required min="1" max="50" step="1" value={{this.weighQuantity}} {{on "input" this.setQuantity}} inputmode="numeric" /><button type="button" class="sl-btn" aria-label="Tăng số cá" {{on "click" (fn this.adjustFishQuantity 1)}}>+</button></div></div>{{/if}}
                {{#unless this.countOnly}}<div class="sl-weigh-weight" hidden={{if this.showWeighWeight false true}}><label>Trọng lượng {{#unless this.weightRequired}}(tùy chọn){{/unless}}<input name="weight_kg" type="text" disabled={{if this.showWeighWeight false true}} required={{this.weightRequired}} maxlength="8" value={{this.weighWeight}} {{on "input" (fn this.setWeighField "weighWeight")}} placeholder="0.00" inputmode="decimal" /></label><span class="sl055-kg">kg</span></div>{{/unless}}
              </div>
              
              <div class="sl-weigh-time-box">
                <div class="sl-time-edit"><span>◷ {{this.weighWhenLabel}}</span><button type="button" class="sl-btn" {{on "click" this.toggleWeighTime}}>✎ Sửa giờ</button></div>
                <div class="sl-weigh-extra" hidden={{if this.showWeighTime false true}}><label>Giờ ghi nhận / cân (trống = hiện tại)<DateTime @name="weighed_at" @value={{this.weighWhen}} @onChange={{this.setWeighWhen}} /></label><label>Giờ lên cá (nếu khác)<DateTime @name="caught_at" @value={{this.weighCaught}} @onChange={{fn this.setWeighField "weighCaught"}} /></label></div>
                
                
                {{#if this.lateConfirmed}}{{#if this.giftWindows.length}}
                  <label>Khung giờ xác nhận (nếu báo muộn cho chương trình quà riêng)
                    <select name="catch_gift_id" {{on "change" this.chooseCatchGift}}><option value="">Theo thời gian chương trình chính</option>{{#each this.giftWindows as |g|}}<option value={{g.id}} selected={{g.selected}}>{{g.title}} · {{g.starts_label}} – {{g.confirmed_cutoff}}</option>{{/each}}</select>
                  </label><small class="sl-muted">Quà chỉ tính trong khung giờ hợp lệ. Nếu chương trình từng tạm dừng, hãy nhập giờ lên cá để hệ thống xác định cá lên ngoài khoảng tạm dừng.</small>
                {{/if}}{{/if}}
              </div>
              <details class="sl-weigh-optional" open={{this.data.photo_required}}><summary>📎 {{if this.data.photo_required "Ảnh bắt buộc" "Ảnh tùy chọn"}} {{if this.photoData "(1)" "(0)"}}</summary><div class="sl-photo-chooser">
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
              </details>
              <details class="sl-weigh-optional"><summary>✎ Ghi chú tùy chọn</summary><label>Ghi chú công khai (tùy chọn)<textarea name="weigh_note" maxlength="250" rows="2" value={{this.weighNote}} {{on "input" (fn this.setWeighField "weighNote")}} placeholder="Nhập ghi chú nếu có…"></textarea></label></details><p class="sl-muted">Cá có cân báo từng con.</p>
              <div data-sorae-draft-slot></div>
              </fieldset>
              {{#if this.uploadProgress}}<div class="sl-upload-progress" role="status"><strong>{{this.progressLabel}}</strong><progress max="100" value={{this.progressPercent}}></progress><p>{{this.progressPercent}}% · {{this.progressBytes}}</p><p>Tốc độ: {{this.progressSpeed}} · Còn khoảng: {{this.progressETA}}</p></div>{{/if}}
              {{#if this.confirmationRequired}}<label class="sorae-late-confirm sl-late-report-confirm"><input type="checkbox" name="late_confirm" value="true" disabled={{this.weighLocked}} checked={{this.lateConfirmed}} {{on "change" this.confirmLate}} /> <span>Xác nhận cá lên hợp lệ trong giờ thi đấu</span></label><small class="sl-muted">{{if this.lateConfirmed "Tính giải theo điều lệ." "Không tích: ghi nhận cá, không tính giải."}}</small>{{/if}}
              <button type="submit" class="sl-btn sl-primary sl-submit" disabled={{this.submittingPhoto}}>{{if this.busy "Đang xử lý…" (if this.uploadFailed "Thử lại" this.reportSaveLabel)}}</button>
            </form>
          </section>
        </div>
      {{/if}}
      {{#if this.weighSuccess}}<div class="sl-modal-backdrop"><section class="sl-modal sl-success" role="dialog" aria-label="Báo cá thành công"><h2>✓ Báo cá thành công</h2><strong>Ô {{this.weighSuccess.seat}} · {{this.weighSuccess.description}}</strong>{{#if this.awardChanged}}<p>🏆 Ô này có thành tích dẫn đầu mới</p>{{/if}}{{#if this.giftChanged}}<div class="sl-success-gifts">{{#each this.newGiftSummary as |g|}}<p>🎁 {{g.count}} phần · {{g.reward}}<br/><small>{{g.title}} · {{if g.pending "Có phần chờ duyệt" "Chờ trao"}}</small></p>{{/each}}</div>{{/if}}<button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" this.reportAgain}}>Báo cá tiếp</button><button type="button" class="sl-btn" {{on "click" this.closeSuccess}}>Về sơ đồ ô</button></section></div>{{/if}}
      {{#unless @onlyWeigh}}<footer class="sl-footer">SORAE TRỰC TIẾP · Đồng bộ khoảng 60 giây khi không nhập liệu · {{if this.sync_error "Đang kết nối lại" "Đang đồng bộ"}}</footer>{{/unless}}
      {{/if}}
    </section>
  </template>
}
