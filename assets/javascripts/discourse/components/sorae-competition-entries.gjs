import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";

function parseLockText(text, capacity) {
  const numbers=new Set();
  for(const part of text.trim().split(/[\s,;]+/).filter(Boolean)){
    if(!/^\d{1,3}(-\d{1,3})?$/.test(part))return null;
    const [a,b=a]=part.split("-").map(Number);
    if(a<1||b<a||b>capacity)return null;
    for(let n=a;n<=b;n++)numbers.add(n);
  }
  return [...numbers].sort((a,b)=>a-b);
}
const localNow=()=>new Date(Date.now()+7*3600000).toISOString().slice(0,16);
const validStart=start=>{if(!/^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d$/.test(start))return false;const t=Date.parse(start+"+07:00");return Number.isFinite(t)&&new Date(t+7*3600000).toISOString().slice(0,16)===start;};
const endOf=(start,minutes)=>validStart(start)&&Number.isFinite(minutes)&&minutes>0&&minutes<=10080?new Date(Date.parse(start+"+07:00")+minutes*60000+7*3600000).toISOString().slice(0,16):"";
function parseSelection(text,max){const ranges=[];for(const v of text.trim().split(/[\s,;]+/).filter(Boolean)){if(!/^\d{1,9}(-\d{1,9})?$/.test(v))return null;const [a,b=a]=v.split("-").map(Number);if(a<1||b<a||b>max)return null;ranges.push([a,b]);}return ranges.length?ranges:null;}
const money=(value)=>Number.isFinite(Number(value))&&value!=null?Number(value).toLocaleString("vi-VN")+" đ":"";
const duration=(minutes)=>Number.isFinite(minutes)&&minutes>0?(Math.floor(minutes/60)?Math.floor(minutes/60)+" giờ":"")+(minutes%60?(Math.floor(minutes/60)?" ":"")+Number((minutes%60).toFixed(2))+" phút":""):"Chưa chọn ca";
const localDisplay=(value)=>{const m=String(value||"").match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}:\d{2})/);return m?m[4]+" · "+m[3]+"/"+m[2]+"/"+m[1]:"—";};
const planText=p=>p.name+" · "+money(p.price);
const shortDate=v=>String(v||"").slice(8,10)+"/"+String(v||"").slice(5,7);
const timeOnly=v=>String(v||"").slice(11,16)||"—";
const timeRange=(start,end,common)=>{if(!start||!end)return "—";const day=start.slice(0,10),endDay=end.slice(0,10),delta=Math.round((Date.parse(endDay)-Date.parse(day))/86400000);return (day!==common.slice(0,10)?shortDate(start)+" · ":"")+timeOnly(start)+" → "+timeOnly(end)+(delta>0?" (+"+delta+" ngày)":"");};
export default class CompetitionEntries extends Component {
  @tracked busy=false; @tracked error=""; @tracked notice="";
  @tracked tab="list"; @tracked query=""; @tracked filter="all"; @tracked limit=25;
  @tracked selected=null; @tracked lockText=null; @tracked importText=""; @tracked preview=false;
  @tracked drawNumber=""; @tracked drawSeat=""; @tracked managerState=null;
  @tracked planId=""; @tracked start=localNow(); @tracked hours="5"; @tracked configs={}; @tracked excludedIds=[];
  @tracked dragId=null;
  @tracked receiveQuery=""; @tracked receiveStatus="all"; @tracked receivePlan="all"; @tracked receiveSort="stt"; @tracked receiveEdit=null;
  @tracked defaultSnapshot=null; @tracked batchProgress=null; @tracked confirmedReceipts={};
  @tracked receiveLimit=40;
  @tracked quickOpen=false; @tracked quickMethod="seat"; @tracked quickText=""; @tracked quickPage=0; @tracked chipExpanded=false; @tracked chipQuery="";
  @tracked mapPage=0; @tracked mapOpen=true; @tracked lockInput=""; @tracked advancedFilters=false;
  get mapGroups(){return Array.from({length:Math.ceil(this.args.data.capacity/40)},(_,i)=>({i,label:(i*40+1)+"–"+Math.min((i+1)*40,this.args.data.capacity),active:i===this.mapPage}));}
  get lockPage(){return this.lockMap.slice(this.mapPage*40,(this.mapPage+1)*40);}
  get drawPage(){return this.drawMap.slice(this.mapPage*40,(this.mapPage+1)*40);}
  get lockedSeats(){return (parseLockText(this.locked,this.args.data.capacity)||[]).map(n=>({n,disabled:!this.preStart||this.busy||(this.args.data.protected_seats||[]).includes(n)}));}
  get openCount(){return this.args.data.capacity-this.lockedSeats.length;}
  get drawSeatValid(){const r=this.drawMap.find(x=>String(x.n)===String(this.drawSeat));return Boolean(this.editable&&this.drawRow&&r&&!r.disabled&&!this.busy);}
  get drawSeatMessage(){if(!this.drawSeat)return "";const r=this.drawMap.find(x=>String(x.n)===String(this.drawSeat));return !r?"Số ô không hợp lệ":r.state==="locked"?"Ô đã khóa":r.disabled?"Ô đã có dữ liệu hoặc không thể xếp": "Ô "+r.n+" có thể xếp";}
  get drawDisabled(){return !this.drawSeatValid;}
  get commonDateLabel(){return shortDate(this.start);}
  get commonClock(){return this.start.split("T")[1]||"";}
  get commonDate(){return this.start.split("T")[0]||"";}
  get defaultEndShort(){const end=endOf(this.start,this.defaultMinutes);return end?timeRange(this.start,end,this.start).split(" → ")[1]:"—";}
  @action chooseMapPage(i){this.mapPage=i;}
  @action toggleMap(){this.mapOpen=!this.mapOpen;}
  @action setLockInput(e){this.lockInput=e.target.value;}
  @action addLockInput(){const parsed=parseLockText(this.lockInput,this.args.data.capacity);if(!this.preStart||this.busy||!parsed?.length||parsed.some(n=>(this.args.data.protected_seats||[]).includes(n))){this.error="Kiểm tra khoảng ô: không khóa ô đã có dữ liệu.";return;}this.lockText=[...new Set([...this.lockedSeats.map(x=>x.n),...parsed])].sort((a,b)=>a-b).join(", ");this.lockInput="";this.error="";}
  @action resetLocks(){this.lockText=null;this.lockInput="";this.error="";}
  @action toggleAdvanced(){this.advancedFilters=!this.advancedFilters;}
  @action setCommonPart(part,e){const v=e.target.value;this.setDefault("start",{target:{value:part==="date"?v+"T"+this.commonClock:this.commonDate+"T"+v}});}
  get commonStartValid(){return validStart(this.start);}
  get commonPlanValid(){return Number.isFinite(this.defaultMinutes)&&this.defaultMinutes>0&&this.defaultMinutes<=10080;}
  get canApplyTime(){return !this.busy&&this.commonStartValid&&this.readySelectionCount>0;}
  get canApplyPlan(){return !this.busy&&this.commonPlanValid&&this.readySelectionCount>0;}


  get rows(){return this.args.data.competition_entries||[];}
  get preStart(){return this.args.data.status==="open";}
  get editable(){return this.preStart||this.args.data.status==="running";}
  get orderEditable(){return this.preStart&&!this.args.data.entry_order_locked_at;}
  get locked(){return this.lockText??(this.args.data.excluded_seats||[]).join(", ");}
  get lockMap(){const parsed=parseLockText(this.locked,this.args.data.capacity)||[];return Array.from({length:this.args.data.capacity},(_,i)=>({n:i+1,locked:parsed.includes(i+1),disabled:!this.preStart||(this.args.data.protected_seats||[]).includes(i+1)||this.busy}));}
  get summary(){return {assigned:this.rows.filter(r=>r.seat).length,unassigned:this.rows.filter(r=>!r.seat).length,received:this.rows.filter(r=>r.received_at||this.confirmedReceipts[r.id]).length,waiting:this.ready.length};}
  get remainingSlots(){return Math.max(0,(this.args.data.competition_capacity??this.args.data.capacity)-this.rows.length);}
  get ready(){return this.rows.filter(r=>r.seat&&!r.received_at&&!this.confirmedReceipts[r.id]&&!(this.args.data.excluded_seats||[]).includes(r.seat));}
  get managerPath(){const pond=this.args.pondId||this.args.data.manager_pond_id;return pond?"/quan-ly-ho-cau/ponds/"+encodeURIComponent(pond):null;}
  get canManagerBatch(){return Boolean(this.managerPath&&this.args.data.manager_batch_supported);}
  get plans(){return (this.managerState?.plans||[]).filter(p=>p.active);}
  get defaultPlans(){return this.plans.map(p=>({...p,label:planText(p),selected:String(p.id)===String(this.planId)}));}
  get defaultMinutes(){return this.args.data.manager_managed?Number(this.plans.find(p=>String(p.id)===String(this.planId))?.minutes):Number(this.hours)*60;}
  get defaultEnd(){return localDisplay(endOf(this.start,this.defaultMinutes));}
  get defaultsValid(){return Boolean(endOf(this.start,this.defaultMinutes))&&this.defaultMinutes<=10080;}
  get selectionPrice(){let sum=0;for(const row of this.selectedReceive){if(row.price==null)return null;sum+=row.price;}return sum;}
  get selectionPriceLabel(){return this.selectionPrice==null?"Chưa xác định":money(this.selectionPrice);}
  get showSelectionPrice(){return this.args.data.manager_managed;}
  get readySelectionCount(){return this.selectedReceive.length;}
  get receiveMore(){return this.filteredReceive.length>this.receiveLimit;}
  get receiveVisible(){return this.filteredReceive.slice(0,this.receiveLimit);}
  get receivePlanOptions(){const plans=new Map(this.plans.map(p=>[String(p.id),p.name+" · "+duration(Number(p.minutes))]));for(const row of this.receiveRows){if(row.planId&&!plans.has(String(row.planId)))plans.set(String(row.planId),row.planLabel);}return [...plans].map(([id,label])=>({id,label,selected:this.receivePlan===id}));}
  get filteredReceive(){const q=this.receiveQuery.trim().toLowerCase();return this.receiveRows.filter(r=>(this.receiveStatus==="all"||this.receiveStatus==="received"&&r.received||this.receiveStatus==="ready"&&r.canEdit||this.receiveStatus==="selected"&&r.checked)&& (this.receivePlan==="all"||String(r.planId)===this.receivePlan)&&[r.entry_number,r.entryLabel,"stt "+r.entry_number,"stt "+r.entryLabel,r.name,r.actual,r.seat,r.seatLabel,"ô "+r.seat,"ô "+r.seatLabel,r.phone].some(v=>String(v??"").toLowerCase().includes(q))).sort((a,b)=>this.receiveSort==="seat"?a.seat-b.seat||a.entry_number-b.entry_number:a.entry_number-b.entry_number);}
  get filteredReady(){return this.filteredReceive.filter(r=>r.canEdit);}
  get hiddenSelected(){return this.selectedReceive.length-this.filteredReady.filter(r=>r.checked).length;}
  get batchLabel(){return this.batchProgress?"Đã xác nhận "+this.batchProgress.done+" / "+this.batchProgress.total+" ô":"";}
  get nextDraw(){return this.rows.find(r=>!r.seat&&!r.received_at)?.entry_number||"";}
  get drawValue(){return this.drawNumber||this.nextDraw;}
  get drawRow(){return this.rows.find(r=>String(r.entry_number)===String(this.drawValue));}
  get drawMap(){return Array.from({length:this.args.data.capacity},(_,i)=>{const n=i+1,r=this.rows.find(x=>x.seat===n),locked=(this.args.data.excluded_seats||[]).includes(n),protectedSeat=(this.args.data.protected_seats||[]).includes(n);return {n,stt:r?.entry_number,title:"Ô "+n+(r?" · STT "+r.entry_number:""),selected:String(this.drawSeat)===String(n),state:locked?"locked":r?"assigned":protectedSeat?"protected":"empty",disabled:this.busy||locked||Boolean(r&&r.id!==this.drawRow?.id)||protectedSeat&&!r||Boolean(this.drawRow?.received_at)};});}
  get parsed(){return this.importText.split(/\r?\n/).map(x=>x.trim()).filter(Boolean).map(line=>{const bits=line.split("|");const m=bits[0].replace(/^\d+[.)]\s*/,"").match(/^(.*?)[ _-]+(0[0-9xX. _-]{8,14})$/);const name=(m?m[1]:bits[0]).replace(/^\d+[.)]\s*/,"").replace(/(?:✅\s*)+$/,"").trim();const phone=bits[1]?.trim()||m?.[2]?.trim()||"";const qty=bits.length>5?Number(bits[5])||1:1;return {name,phone,qty};});}
  get importCount(){return this.parsed.reduce((n,r)=>n+r.qty,0);}
  get importValid(){return this.importCount>0&&this.importCount<=this.remainingSlots&&this.parsed.every(r=>r.name&&Number.isInteger(r.qty)&&r.qty>0);}
  get filtered(){const q=this.query.trim().toLowerCase();return this.rows.filter(r=>(this.filter==="all"||this.filter==="assigned"&&r.seat||this.filter==="received"&&r.received_at||this.filter==="unassigned"&&!r.seat||this.filter==="ready"&&r.seat&&!r.received_at)&&[r.entry_number,"stt "+r.entry_number,r.name,r.actual_angler,r.phone,r.seat,"ô "+r.seat].some(v=>String(v??"").toLowerCase().includes(q)));}
  get visible(){return this.filtered.slice(0,this.limit).map(r=>({...r,open:this.listTab&&this.selected===r.id,unreceived:!r.received_at&&this.editable,disableUp:!this.orderEditable||this.busy||this.rows[0]?.id===r.id,disableDown:!this.orderEditable||this.busy||this.rows.at(-1)?.id===r.id,registrant:r.registrant_name||r.name,paymentLabel:({unpaid:"Chưa ghi thu",deposit:"Đã ghi cọc",paid:"Đã ghi đủ"})[r.payment_status],statusLabel:r.received_at?"Đã nhận":r.seat?"Đã xếp":"Chưa xếp"}));}
  get more(){return this.filtered.length>this.limit;}
  get receiveRows(){const defaults=this.defaultSnapshot||{planId:this.planId,start:this.start,hours:this.hours};return this.rows.filter(r=>r.seat).map(r=>{
    const received=Boolean(r.received_at||this.confirmedReceipts[r.id]),saved=this.confirmedReceipts[r.id]||{};
    const config=this.configs[r.id]||{},planId=received?(r.receipt_plan_id??saved.planId??""):(config.planId??defaults.planId);
    const plan=this.plans.find(p=>String(p.id)===String(planId)),start=received?(r.receipt_started_at||saved.start||""):(config.start??defaults.start),hours=config.hours??defaults.hours;
    const minutes=received?(r.receipt_minutes??saved.minutes??null):(this.args.data.manager_managed?Number(plan?.minutes):Number(hours)*60);
    const end=received?(r.receipt_ends_at||saved.end||""):endOf(start,minutes),actual=received?(r.actual_angler||saved.actual||""):(config.name??"");
    const rawPrice=received?(r.receipt_price??saved.price??null):plan?.price,price=rawPrice==null?null:Number(rawPrice);
    const canEdit=!received&&this.editable&&!(this.args.data.excluded_seats||[]).includes(r.seat);
    const label=received?(r.receipt_plan_name||saved.planLabel||""):(plan?.name||"");
    return {...r,received,checked:canEdit&&!this.excludedIds.some(id=>String(id)===String(r.id)),planId,plans:this.plans.map(p=>({...p,label:planText(p),selected:String(p.id)===String(planId)})),start,hours,actual,end,minutes,price,
      displayName:actual||r.name,entryLabel:String(r.entry_number).padStart(3,"0"),seatLabel:String(r.seat).padStart(2,"0"),planLabel:label,longPlan:Number(minutes)>=600,durationLabel:duration(minutes),priceLabel:money(price),startLabel:localDisplay(start),endLabel:localDisplay(end),timeLabel:timeRange(start,end,this.start),endShort:end?timeRange(start,end,start).split(" → ")[1]:"—",hasTime:Boolean(start&&end),expanded:this.receiveEdit===r.id,canEdit,clock:start.split("T")[1]||"",date:start.split("T")[0]||"",dayLabel:shortDate(start),invalidStart:!validStart(start)};
    });}
  get selectedReceive(){return this.receiveRows.filter(r=>r.checked&&!r.received);}
  get receiveValid(){return this.editable&&!this.busy&&(!this.args.data.manager_managed||this.canManagerBatch&&this.managerState)&&this.selectedReceive.length>0&&this.selectedReceive.every(r=>r.end&&r.start&&r.minutes>0&&r.minutes<=10080&&(!this.args.data.manager_managed||r.planId));}
  get selectAll(){return this.filteredReady.length>0&&this.filteredReady.every(r=>r.checked);}
  get listTab(){return this.tab==="list";} get lockTab(){return this.tab==="lock";} get drawTab(){return this.tab==="draw";} get receiveTab(){return this.tab==="receive";}
  @action openSection(tab){this.tab=tab==="sorae-competition-lock"?"lock":tab;this.query="";this.filter="all";this.limit=25;this.mapPage=0;this.mapOpen=true;if(this.receiveTab&&this.canManagerBatch&&!this.managerState)this.loadPlans();}
  @action setQuery(e){this.query=e.target.value;this.limit=25;} @action setFilter(e){this.filter=e.target.value;this.limit=25;}
  @action showMore(){this.limit+=25;} @action toggle(id){this.selected=this.selected===id?null:id;}
  @action setLock(e){this.lockText=e.target.value;} @action setImport(e){this.importText=e.target.value;this.preview=false;}
  @action showPreview(){this.preview=true;} @action setDraw(e){this.drawNumber=e.target.value;}
  @action setDrawSeat(e){this.drawSeat=e.target.value;const n=Number(this.drawSeat);if(n>=1&&n<=this.args.data.capacity)this.mapPage=Math.floor((n-1)/40);} @action chooseDrawSeat(n){this.drawSeat=String(n);}
  @action selectDraw(r){if(r.received_at||this.busy)return;this.mapOpen=true;this.drawNumber=String(r.entry_number);this.drawSeat=r.seat?String(r.seat):"";if(r.seat){this.mapPage=Math.floor((r.seat-1)/40);}requestAnimationFrame(()=>{const f=document.getElementById("sl052-draw-form");f?.scrollIntoView({block:"start",behavior:"smooth"});f?.elements.seat?.focus({preventScroll:true});});}
  @action toggleLock(n){const parsed=parseLockText(this.locked,this.args.data.capacity);if(!parsed){this.error="Sửa khoảng ô không hợp lệ trước.";return;}this.lockText=(parsed.includes(n)?parsed.filter(x=>x!==n):[...parsed,n].sort((a,b)=>a-b)).join(", ");}
  async post(endpoint,data){if(this.busy)return false;this.busy=true;this.error="";this.notice="";try{await ajax("/giai-dau/"+this.args.data.id+"/"+endpoint+".json",{type:"POST",data});await this.args.onRefresh();return true;}catch(e){this.error=e?.jqXHR?.responseJSON?.errors?.join(". ")||e?.responseJSON?.errors?.join(". ")||e.message||"Không lưu được";return false;}finally{this.busy=false;}}
  @action async saveLocks(e){e.preventDefault();if(this.lockInput.trim()){this.error="Bấm + Khóa để thêm số ô vừa nhập, sau đó lưu.";return;}if(!parseLockText(this.locked,this.args.data.capacity)){this.error="Khoảng ô không hợp lệ.";return;}if(await this.post("competition-setup",{excluded_seats:this.locked}))this.lockText=null;}
  @action async importRows(){if(this.importValid&&await this.post("entries",{operation:"import",entries_text:this.importText})){this.importText="";this.preview=false;this.notice="Đã thêm danh sách.";}}
  @action async add(e){e.preventDefault();const form=e.currentTarget;if(await this.post("entries",{operation:"add",...Object.fromEntries(new FormData(form)),quantity:"1"}))form.reset();}
  @action publicList(){const enabled=!this.args.data.public_entry_list;if(!enabled||window.confirm("Công khai STT, tên và ô theo quyền riêng tư hiện có?"))return this.post("entries",{operation:"public_list",enabled:String(enabled)});}
  @action lockOrder(){if(this.args.data.entry_order_locked_at&&this.rows.some(r=>r.seat||r.received_at)&&!window.confirm("Mở chỉnh STT? Ô đã bốc, ca câu và thanh toán giữ nguyên."))return;return this.post("entries",{operation:"lock_order",enabled:String(!this.args.data.entry_order_locked_at)});}
  async move(id,position){if(!this.orderEditable||this.busy)return;const ids=this.rows.map(r=>r.id),from=ids.indexOf(id);if(from<0||!Number.isInteger(position)||position<0||position>=ids.length)return;const before=ids.join(",");ids.splice(from,1);ids.splice(position,0,id);if(before===ids.join(","))return;return this.post("entries",{operation:"reorder",entry_ids:ids.join(","),previous_entry_ids:before});}
  @action shift(id,delta){return this.move(id,this.rows.findIndex(r=>r.id===id)+delta);}
  @action moveTo(id,e){e.preventDefault();return this.move(id,Number(new FormData(e.currentTarget).get("position"))-1);}
  @action dragStart(id,e){if(!this.orderEditable)return;this.dragId=id;e.dataTransfer?.setData("text/plain",String(id));}
  @action dragOver(e){if(this.orderEditable&&this.dragId)e.preventDefault();}
  @action drop(id,e){e.preventDefault();if(this.dragId){const from=this.dragId;this.dragId=null;return this.move(from,this.rows.findIndex(r=>r.id===id));}}
  @action dragEnd(){this.dragId=null;}
  @action edit(id,e){e.preventDefault();return this.post("entries",{operation:"edit",entry_id:id,...Object.fromEntries(new FormData(e.currentTarget))});}
  @action remove(id){const reason=window.prompt("Lý do xóa suất (ít nhất 3 ký tự).");if(reason?.trim().length>=3)return this.post("entries",{operation:"delete",entry_id:id,reason});}
  @action payment(id,e){e.preventDefault();return this.post("entries",{...Object.fromEntries(new FormData(e.currentTarget)),operation:"payment",entry_id:id});}
  @action swap(id,e){e.preventDefault();return this.post("entries",{operation:"swap",entry_id:id,...Object.fromEntries(new FormData(e.currentTarget))});}
  @action unassign(id){if(window.confirm("Gỡ kết quả ô đã bốc?"))return this.post("entries",{operation:"unassign",entry_id:id});}
  @action async quickAssign(e){e.preventDefault();if(!this.drawSeatValid)return;const form=e.currentTarget;if(await this.post("entries",{operation:"assign",entry_id:this.drawRow.id,entry_number:this.drawValue,seat:this.drawSeat})){this.drawNumber="";this.drawSeat="";form.elements.seat.focus();}}
  @action async loadPlans(){if(!this.managerPath||this.busy)return;this.busy=true;try{this.managerState=await ajax(this.managerPath+".json");if(!this.planId)this.planId=String(this.plans[0]?.id||"");if(this.defaultSnapshot&&!this.defaultSnapshot.planId)this.defaultSnapshot={...this.defaultSnapshot,planId:this.planId};}catch(e){this.error="Không tải được gói ca Manager.";}finally{this.busy=false;}}
  @action setDefault(field,e){if(!this.defaultSnapshot)this.defaultSnapshot={planId:this.planId,start:this.start,hours:this.hours};this[field]=e.target.value;}
  @action receiveFilter(field,e){this[field]=e.target.value;this.receiveLimit=40;}
  @action receiveShowMore(){this.receiveLimit+=40;}
  @action toggleReceiveEdit(id){this.receiveEdit=this.receiveEdit===id?null:id;}
  @action applyDefaults(){if(!this.defaultsValid||this.busy)return;const next={...this.configs};for(const r of this.selectedReceive)next[r.id]={...next[r.id],planId:this.planId,start:this.start,hours:this.hours};this.configs=next;this.notice="Đã áp dụng cho "+this.selectedReceive.length+" ô.";}
  @action applyCommonTime(){if(!this.canApplyTime)return;const next={...this.configs};for(const r of this.selectedReceive)next[r.id]={...next[r.id],start:this.start};this.configs=next;this.notice="Đã áp dụng giờ vào cho "+this.readySelectionCount+" ô.";}
  @action applyCommonPlan(){if(!this.canApplyPlan)return;const next={...this.configs};for(const r of this.selectedReceive)next[r.id]={...next[r.id],...(this.args.data.manager_managed?{planId:this.planId}:{hours:this.hours})};this.configs=next;this.notice="Đã áp dụng gói ca cho "+this.readySelectionCount+" ô.";}
  @action preventSubmit(e){e.preventDefault();}
  @action setRowPart(id,part,e){const r=this.receiveRows.find(x=>x.id===id);if(!r?.canEdit||this.busy)return;const v=e.target.value;this.setConfig(id,"start",{target:{value:part==="date"?v+"T"+r.clock:r.date+"T"+v}});}
  get selectedChips(){return this.selectedReceive.slice().sort((a,b)=>a.seat-b.seat);}
  get showChipToggle(){return this.chipExpanded||this.chipMore>0;}
  get chipMore(){return Math.max(0,this.selectedChips.length-10);}
  get chipVisible(){return this.chipExpanded?this.selectedChips.filter(r=>String(r.seat).includes(this.chipQuery.trim())):this.selectedChips.slice(0,10);}
  @action toggleChips(){this.chipExpanded=!this.chipExpanded;this.chipQuery="";}
  @action setChipQuery(e){this.chipQuery=e.target.value;}
  @action removeChip(id){if(!this.busy)this.selectReceive(id,{target:{checked:false}});}
  @action chooseAllReady(){if(!this.busy)this.excludedIds=[];}
  @action toggleQuick(){this.quickOpen=!this.quickOpen;}
  @action setQuickMethod(e){this.quickMethod=e.target.value;}
  @action setQuickText(e){this.quickText=e.target.value;}
  @action chooseQuickPage(i){this.quickPage=i;}
  get quickGroups(){return this.mapGroups.map(g=>({...g,active:g.i===this.quickPage}));}
  get quickMap(){const bySeat=new Map(this.receiveRows.map(r=>[r.seat,r]));return Array.from({length:Math.max(0,Math.min(40,this.args.data.capacity-this.quickPage*40))},(_,i)=>{const n=this.quickPage*40+i+1,r=bySeat.get(n),locked=(this.args.data.excluded_seats||[]).includes(n);return {n,id:r?.id,checked:Boolean(r?.checked),disabled:this.busy||!r?.canEdit,state:locked?"locked":r?.received?"received":r?.checked?"selected":r?.canEdit?"ready":"empty"};});}
  @action toggleQuickSeat(id){const r=this.receiveRows.find(x=>x.id===id);if(r?.canEdit&&!this.busy)this.selectReceive(id,{target:{checked:!r.checked}});}
  @action applyQuick(){if(this.busy)return;const key=this.quickMethod==="seat"?"seat":"entry_number",max=key==="seat"?this.args.data.capacity:Math.max(0,...this.rows.map(r=>r.entry_number));const ranges=parseSelection(this.quickText,max);if(!ranges){this.error="Nhập số hoặc khoảng hợp lệ, ví dụ 1, 5, 10-30.";return;}const matched=this.ready.filter(r=>ranges.some(([a,b])=>r[key]>=a&&r[key]<=b));const merged=ranges.slice().sort((a,b)=>a[0]-b[0]).reduce((acc,[a,b])=>{const last=acc.at(-1);if(last&&a<=last[1]+1)last[1]=Math.max(last[1],b);else acc.push([a,b]);return acc;},[]),total=merged.reduce((sum,[a,b])=>sum+b-a+1,0);this.excludedIds=this.ready.filter(r=>!matched.some(x=>x.id===r.id)).map(r=>r.id);this.error="";this.notice="Đã chọn "+matched.length+" ô"+(total>matched.length?" · "+(total-matched.length)+" số không sẵn sàng":"")+".";}
  @action setConfig(id,field,e){this.configs={...this.configs,[id]:{...this.configs[id],[field]:e.target.value}};}
  @action selectReceive(id,e){if(this.busy)return;this.excludedIds=e.target.checked?this.excludedIds.filter(n=>String(n)!==String(id)):[...new Set([...this.excludedIds,id])];}
  @action toggleAll(e){const ids=new Set(this.filteredReady.map(r=>String(r.id)));this.excludedIds=e.target.checked?this.excludedIds.filter(id=>!ids.has(String(id))):[...new Set([...this.excludedIds,...this.filteredReady.map(r=>r.id)])];}
  @action clearReceiveSelection(){if(!this.busy)this.excludedIds=this.ready.map(r=>r.id);}
  @action async receiveBatch(){
    if(!this.receiveValid||!window.confirm("Nhận "+this.selectedReceive.length+" ô theo giờ và gói ca đã chọn? Không tự thu tiền."))return;
    const selected=this.selectedReceive;this.busy=true;this.error="";this.notice="";let done=0;this.batchProgress={done:0,total:selected.length};
    try{
      for(let i=0;i<selected.length;i+=25){const chunk=selected.slice(i,i+25);
        if(this.args.data.manager_managed){
          this.managerState=await ajax(this.managerPath+"/command.json",{type:"POST",data:{operation:"receive_competition_batch",revision:this.managerState.profile.revision,request_key:crypto.randomUUID(),payload:JSON.stringify({tournament_id:this.args.data.id,entries:chunk.map(r=>({id:r.id,plan_id:Number(r.planId),started_at:r.start,name:r.actual}))})}});
        }else await ajax("/giai-dau/"+this.args.data.id+"/entries.json",{type:"POST",data:{operation:"receive_batch",entry_numbers:chunk.map(r=>r.entry_number).join(","),receive_settings:JSON.stringify(chunk.map(r=>({id:r.id,started_at:r.start,ends_at:r.end,name:r.actual}))) }});
        done+=chunk.length;
        this.confirmedReceipts={...this.confirmedReceipts,...Object.fromEntries(chunk.map(r=>[r.id,{planId:r.planId,planLabel:r.planLabel,start:r.start,end:r.end,minutes:r.minutes,price:r.price,actual:r.actual}]))};
        this.batchProgress={done,total:selected.length};
      }
      this.notice="Đã nhận "+done+" ô.";
    }catch(e){this.error="Đã nhận "+done+"/"+selected.length+" ô. "+(e?.jqXHR?.responseJSON?.errors?.join(". ")||"Không nhận được nhóm tiếp theo; kiểm tra trước khi thử lại.");if(this.canManagerBatch){try{this.managerState=await ajax(this.managerPath+".json");}catch{this.managerState=null;}}}
    finally{try{await this.args.onRefresh();}finally{this.busy=false;}}
  }
  <template>
    <section class="sl-panel sl-competition-setup sl-competition-hub" id="sorae-competition-section">
      <h2>📋 Quản lý giải đấu</h2>
      <div class="sl-competition-stats sl-competition-v48-stats"><div><small>Ô thi đấu</small><strong>{{@data.competition_capacity}} / {{@data.capacity}}</strong></div><div><small>Đăng ký</small><strong>{{this.rows.length}} / {{@data.competition_capacity}}</strong></div><div><small>Đã xếp ô</small><strong>{{this.summary.assigned}} / {{this.rows.length}}</strong></div><div><small>Đã nhận ô</small><strong>{{this.summary.received}} / {{this.rows.length}}</strong></div></div>
      <div class="sl-competition-shortcuts sl-competition-v48-tabs">
        <button id="sorae-competition-lock-tab" class={{if this.lockTab "sl-btn sl-primary" "sl-btn"}} type="button" aria-pressed={{this.lockTab}} {{on "click" (fn this.openSection "lock")}}>🔒 Khóa ô câu</button>
        <button class={{if this.listTab "sl-btn sl-primary" "sl-btn"}} type="button" aria-pressed={{this.listTab}} {{on "click" (fn this.openSection "list")}}>📋 Danh sách đăng ký</button>
        <button class={{if this.drawTab "sl-btn sl-primary" "sl-btn"}} type="button" aria-pressed={{this.drawTab}} {{on "click" (fn this.openSection "draw")}}>▦ Xếp ô bốc thăm</button>
        <button class={{if this.receiveTab "sl-btn sl-primary" "sl-btn"}} type="button" aria-pressed={{this.receiveTab}} {{on "click" (fn this.openSection "receive")}}>↪ Nhận ô</button>
      </div>
      {{#if this.error}}<p role="alert" class="sl-competition-error">{{this.error}}</p>{{/if}}{{#if this.notice}}<p role="status">{{this.notice}}</p>{{/if}}
      {{#if this.lockTab}}<section id="sorae-competition-lock" class="sl-competition-subpanel sl050-setup"><h3>Khóa ô câu</h3>
      <div class="sl-competition-stats"><div><small>Tổng số ô</small><strong>{{@data.capacity}}</strong></div><div><small>Ô thi đấu</small><strong>{{this.openCount}}</strong></div><div><small>Ô khóa</small><strong>{{this.lockedSeats.length}}</strong></div></div>
      <div class="sl050-lock-list"><strong>Ô không thi đấu</strong><div class="sl050-chips">{{#each this.lockedSeats key="n" as |s|}}<button type="button" class="sl-btn" disabled={{s.disabled}} {{on "click" (fn this.toggleLock s.n)}}>Ô {{s.n}} ×</button>{{else}}<small>Chưa khóa ô nào.</small>{{/each}}</div></div>
      {{#if this.preStart}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.saveLocks}}><label>Nhập nhanh số ô<input value={{this.lockInput}} {{on "input" this.setLockInput}} placeholder="12, 15, 21-25" /></label><button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.addLockInput}}>+ Khóa</button><button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.resetLocks}}>Hoàn tác</button><button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>Lưu thay đổi</button></form>{{else}}<p>Đã bắt đầu giải, không thay đổi khóa ô.</p>{{/if}}
      <div class="sl-section-head"><strong>Sơ đồ ô câu</strong><button type="button" class="sl-btn" aria-expanded={{this.mapOpen}} {{on "click" this.toggleMap}}>{{if this.mapOpen "Thu gọn" "Mở sơ đồ"}}</button></div>
      {{#if this.mapOpen}}<div class="sl050-ranges">{{#each this.mapGroups key="i" as |g|}}<button type="button" class={{if g.active "sl-btn sl-primary" "sl-btn"}} aria-pressed={{g.active}} {{on "click" (fn this.chooseMapPage g.i)}}>{{g.label}}</button>{{/each}}</div><div class="sl-lock-map sl050-map">{{#each this.lockPage key="n" as |s|}}<button type="button" data-locked={{s.locked}} disabled={{s.disabled}} aria-pressed={{s.locked}} {{on "click" (fn this.toggleLock s.n)}}>{{s.n}}</button>{{/each}}</div><p class="sl-muted">Đỏ: khóa · Xám mờ: không thể thao tác</p>{{/if}}</section>{{/if}}
      {{#if this.listTab}}<section class="sl-competition-subpanel"><h3>Danh sách đăng ký · Còn {{this.remainingSlots}} suất</h3>
        {{#if this.editable}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.add}}><label>Tên người đăng ký<input name="name" maxlength="120" required /></label><label>SĐT (tùy chọn)<input name="phone" maxlength="40" /></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Thêm suất</button></form>
        <details><summary>Nhập danh sách hàng loạt</summary><div class="sl-competition-form"><label>Mỗi dòng: tên - SĐT (tùy chọn)<textarea rows="6" value={{this.importText}} {{on "input" this.setImport}} placeholder="Anh Cường Phú Thọ - 09xxxxxxxx"></textarea></label><button type="button" class="sl-btn" {{on "click" this.showPreview}}>Xem trước</button></div>{{#if this.preview}}<p>{{this.importCount}} suất · Còn {{this.remainingSlots}} ô</p>{{#each this.parsed as |r|}}<p>{{r.name}}{{#if r.phone}} · {{r.phone}}{{/if}} · {{r.qty}} suất</p>{{/each}}<button class="sl-btn sl-primary" type="button" disabled={{if this.importValid this.busy true}} {{on "click" this.importRows}}>Nhập danh sách</button>{{/if}}</details>
        {{#if @data.can_manage_privacy}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.publicList}}>{{if @data.public_entry_list "Tắt công khai danh sách" "Bật công khai danh sách"}}</button>{{/if}}
        {{#if this.preStart}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.lockOrder}}>{{if @data.entry_order_locked_at "Mở chỉnh sửa STT" "Chốt STT"}}</button>{{/if}}{{/if}}
      </section>{{/if}}
      {{#if this.drawTab}}<section class="sl-competition-subpanel sl050-setup"><h3>Xếp ô bốc thăm thủ công</h3><div class="sl-competition-stats"><div><small>Đã xếp</small><strong>{{this.summary.assigned}}</strong></div><div><small>Chưa xếp</small><strong>{{this.summary.unassigned}}</strong></div></div>
      {{#if this.editable}}<form id="sl052-draw-form" data-sorae-draft="normal" class="sl-competition-form sl052-draw-form" {{on "submit" this.quickAssign}}>{{#if this.drawRow}}<div class="sl052-draw-person"><small>Đang xếp ô</small><strong>STT {{this.drawRow.entry_number}} · {{this.drawRow.name}}</strong></div>{{/if}}<label>STT<input name="entry_number" type="number" min="1" value={{this.drawValue}} {{on "input" this.setDraw}} required /></label><label>Số ô bốc<input name="seat" type="number" min="1" max={{@data.capacity}} value={{this.drawSeat}} {{on "input" this.setDrawSeat}} required /></label><button class="sl-btn sl-primary" disabled={{this.drawDisabled}} type="submit">Lưu &amp; tiếp theo</button></form><p role="status">{{this.drawSeatMessage}}</p>{{/if}}
      <div class="sl-section-head"><strong>Sơ đồ ô câu</strong><button type="button" class="sl-btn" aria-expanded={{this.mapOpen}} {{on "click" this.toggleMap}}>{{if this.mapOpen "Thu gọn" "Mở sơ đồ"}}</button></div>{{#if this.mapOpen}}<div class="sl050-ranges">{{#each this.mapGroups key="i" as |g|}}<button type="button" class={{if g.active "sl-btn sl-primary" "sl-btn"}} aria-pressed={{g.active}} {{on "click" (fn this.chooseMapPage g.i)}}>{{g.label}}</button>{{/each}}</div><div class="sl-lock-map sl-draw-map sl050-map">{{#each this.drawPage key="n" as |s|}}<button type="button" data-state={{s.state}} aria-pressed={{s.selected}} disabled={{s.disabled}} title={{s.title}} {{on "click" (fn this.chooseDrawSeat s.n)}}>{{s.n}}</button>{{/each}}</div><p class="sl-muted">Xanh lá: đã xếp · Đỏ: khóa · Xám: đã có dữ liệu · Xanh dương: đang chọn</p>{{/if}}</section>{{/if}}
      {{#if this.receiveTab}}<section class="sl-competition-subpanel sl049-receive"><div class="sl-section-head"><h3>Nhận ô đã bốc thăm</h3><span class="sl049-receive-counter">{{this.ready.length}} suất sẵn sàng</span></div>
        {{#if this.editable}}
          {{#if @data.manager_managed}}{{#if this.canManagerBatch}}{{#unless this.managerState}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.loadPlans}}>Tải gói ca Manager</button>{{/unless}}{{else}}<p>Chủ hồ nhận ô trong Manager.</p>{{/if}}{{/if}}
          <form data-sorae-draft="normal" class="sl049-defaults sl051-common" {{on "submit" this.preventSubmit}}><h4>Thiết lập chung · {{this.readySelectionCount}} ô đã chọn</h4>
            <div class="sl051-common-grid"><div><label>Giờ vào chung (24h)<input type="text" maxlength="5" placeholder="HH:mm" pattern="(?:[01][0-9]|2[0-3]):[0-5][0-9]" value={{this.commonClock}} disabled={{this.busy}} {{on "input" (fn this.setCommonPart "time")}} /></label><details><summary>Ngày {{this.commonDateLabel}} · sửa ngày</summary><input aria-label="Ngày nhận ô" type="date" value={{this.commonDate}} disabled={{this.busy}} {{on "input" (fn this.setCommonPart "date")}} /></details>{{#unless this.commonStartValid}}<small role="alert">Nhập giờ từ 00:00 đến 23:59 và ngày hợp lệ.</small>{{/unless}}<button class="sl-btn sl-primary" type="button" disabled={{unless this.canApplyTime true}} {{on "click" this.applyCommonTime}}>Áp dụng giờ vào</button></div>
            <div>{{#if @data.manager_managed}}<label>Gói ca chung<select disabled={{this.busy}} {{on "change" (fn this.setDefault "planId")}}><option value="">Chọn gói ca</option>{{#each this.defaultPlans as |p|}}<option value={{p.id}} selected={{p.selected}}>{{p.label}}</option>{{/each}}</select></label>{{else}}<label>Thời lượng chung (giờ)<input type="number" min="0.25" max="168" step="0.25" disabled={{this.busy}} value={{this.hours}} {{on "input" (fn this.setDefault "hours")}} /></label>{{/if}}<small>Giữ nguyên giờ vào từng ô</small><button class="sl-btn sl-primary" type="button" disabled={{unless this.canApplyPlan true}} {{on "click" this.applyCommonPlan}}>Áp dụng gói ca</button></div></div></form>
        {{/if}}
        <div class="sl049-receive-filters"><label>Tìm STT / ô / tên<input type="search" value={{this.receiveQuery}} placeholder="Tên, STT, số ô" {{on "input" (fn this.receiveFilter "receiveQuery")}} /></label><button type="button" class="sl-btn" aria-expanded={{this.advancedFilters}} {{on "click" this.toggleAdvanced}}>Bộ lọc {{if this.advancedFilters "▴" "▾"}}</button><div class="sl050-extra-filters" hidden={{unless this.advancedFilters true}}><label>Trạng thái<select {{on "change" (fn this.receiveFilter "receiveStatus")}}> <option value="all">Tất cả</option><option value="ready">Chờ nhận</option><option value="received">Đã nhận</option><option value="selected">Đã chọn</option></select></label>{{#if @data.manager_managed}}<label>Gói ca<select {{on "change" (fn this.receiveFilter "receivePlan")}}><option value="all">Tất cả gói</option>{{#each this.receivePlanOptions as |p|}}<option value={{p.id}} selected={{p.selected}}>{{p.label}}</option>{{/each}}</select></label>{{/if}}<label>Sắp xếp<select {{on "change" (fn this.receiveFilter "receiveSort")}}><option value="stt">STT</option><option value="seat">Số ô</option></select></label></div></div>
        {{#if this.editable}}
          <div class="sl051-selection">
            <div class="sl051-selection-actions"><label><input type="checkbox" checked={{this.selectAll}} disabled={{this.busy}} {{on "change" this.toggleAll}} /> Chọn kết quả lọc</label><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.chooseAllReady}}>Chọn tất cả {{this.ready.length}} ô</button><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.clearReceiveSelection}}>Bỏ chọn</button><button class="sl-btn" type="button" aria-expanded={{this.quickOpen}} {{on "click" this.toggleQuick}}>Chọn nhanh {{if this.quickOpen "▴" "▾"}}</button></div>
            {{#if this.quickOpen}}<div class="sl051-quick"><div class="sl051-quick-actions"><label>Chọn theo<select {{on "change" this.setQuickMethod}}><option value="seat">Số ô</option><option value="stt">STT</option></select></label><label>Số / khoảng<input value={{this.quickText}} placeholder="1, 5, 10-30" {{on "input" this.setQuickText}} /></label><button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" this.applyQuick}}>Chọn theo số (thay thế)</button></div><div class="sl050-ranges">{{#each this.quickGroups key="i" as |g|}}<button type="button" class={{if g.active "sl-btn sl-primary" "sl-btn"}} aria-pressed={{g.active}} {{on "click" (fn this.chooseQuickPage g.i)}}>{{g.label}}</button>{{/each}}</div><div class="sl051-quick-map">{{#each this.quickMap key="n" as |q|}}<button type="button" data-state={{q.state}} aria-pressed={{q.checked}} disabled={{q.disabled}} {{on "click" (fn this.toggleQuickSeat q.id)}}>{{q.n}}{{#if q.checked}}<small>✓</small>{{/if}}</button>{{/each}}</div><small>Xanh: đã chọn · Trắng: chờ nhận · Xám: chưa xếp / đã nhận · Đỏ: khóa</small></div>{{/if}}
            <div class="sl051-chip-heading"><strong>Đã chọn {{this.readySelectionCount}} ô</strong>{{#if this.hiddenSelected}}<small>{{this.hiddenSelected}} ngoài bộ lọc</small>{{/if}}{{#if this.showChipToggle}}<button type="button" class="sl-btn" aria-expanded={{this.chipExpanded}} {{on "click" this.toggleChips}}>{{if this.chipExpanded "Thu gọn" "Xem tất cả"}}</button>{{/if}}</div>
            {{#if this.chipExpanded}}<input type="search" aria-label="Tìm ô đã chọn" placeholder="Tìm số ô đã chọn" value={{this.chipQuery}} {{on "input" this.setChipQuery}} />{{/if}}
            <div class="sl051-chips" data-expanded={{this.chipExpanded}}>{{#each this.chipVisible key="id" as |r|}}<button class="sl051-chip" type="button" aria-label="Bỏ chọn ô {{r.seat}}" disabled={{this.busy}} {{on "click" (fn this.removeChip r.id)}}>Ô {{r.seat}} <span aria-hidden="true">×</span></button>{{/each}}{{#unless this.chipExpanded}}{{#if this.chipMore}}<button class="sl051-chip sl051-more" type="button" {{on "click" this.toggleChips}}>+{{this.chipMore}} ô</button>{{/if}}{{/unless}}</div>
          </div>
        {{/if}}
        {{#each this.receiveVisible key="id" as |r|}}
          <form data-sorae-draft="normal" class="sl051-row" data-received={{r.received}} data-selected={{r.checked}} {{on "submit" this.preventSubmit}}>
            <div class="sl051-row-seat">{{#if r.canEdit}}<input type="checkbox" aria-label="Chọn STT {{r.entry_number}}, ô {{r.seat}}" checked={{r.checked}} disabled={{this.busy}} {{on "change" (fn this.selectReceive r.id)}} />{{else}}<span>{{if r.received "✓" "—"}}</span>{{/if}}<div class="sl049-seat"><small>Ô</small><strong>{{r.seatLabel}}</strong></div></div>
            <div class="sl051-row-person"><strong>{{r.name}}</strong><small>STT {{r.entryLabel}}</small>{{#if r.canEdit}}<input aria-label="Người trực tiếp câu, STT {{r.entry_number}}" value={{r.actual}} maxlength="120" placeholder="Tên người câu (nếu khác)" disabled={{this.busy}} {{on "input" (fn this.setConfig r.id "name")}} />{{else}}{{#if r.actual}}<small>Người câu: {{r.actual}}</small>{{/if}}{{/if}}</div>
            {{#if r.canEdit}}
              <div class="sl051-row-plan">{{#if @data.manager_managed}}<label>Gói ca<select disabled={{this.busy}} {{on "change" (fn this.setConfig r.id "planId")}}><option value="">Chọn gói ca</option>{{#each r.plans as |p|}}<option value={{p.id}} selected={{p.selected}}>{{p.label}}</option>{{/each}}</select></label>{{else}}<label>Thời lượng (giờ)<input type="number" min="0.25" max="168" step="0.25" value={{r.hours}} disabled={{this.busy}} {{on "input" (fn this.setConfig r.id "hours")}} /></label>{{/if}}</div>
              <div class="sl051-row-start"><label>Giờ vào<input type="text" aria-invalid={{r.invalidStart}} maxlength="5" placeholder="HH:mm" pattern="(?:[01][0-9]|2[0-3]):[0-5][0-9]" value={{r.clock}} disabled={{this.busy}} {{on "input" (fn this.setRowPart r.id "time")}} /></label><details><summary>{{r.dayLabel}} · ngày</summary><input aria-label="Ngày vào, STT {{r.entry_number}}" type="date" value={{r.date}} disabled={{this.busy}} {{on "input" (fn this.setRowPart r.id "date")}} /></details></div>
              <div class="sl051-row-end"><small>Giờ ra</small><strong>{{r.endShort}}</strong>{{#if r.invalidStart}}<small role="alert">Giờ không hợp lệ</small>{{/if}}</div>
            {{else}}<div class="sl051-row-plan"><small>{{r.planLabel}}</small><strong>{{r.durationLabel}}</strong></div><div class="sl051-row-start">{{#if r.hasTime}}<small>{{r.timeLabel}}</small>{{/if}}</div><div class="sl051-row-end">{{#if r.received}}<small class="sl049-done">Đã nhận</small>{{else}}<small>Chưa nhận</small>{{/if}}</div>{{/if}}
            <div class="sl051-row-price"><small>Giá ca</small><strong>{{r.priceLabel}}</strong></div>
          </form>
        {{else}}<p>Không có ô phù hợp.</p>{{/each}}
        {{#if this.receiveMore}}<button class="sl-btn" type="button" {{on "click" this.receiveShowMore}}>Xem thêm 40 ô</button>{{/if}}
        {{#if this.editable}}<div class="sl049-receive-footer">{{#if this.batchProgress}}<div class="sl049-batch-progress" role="status"><span>{{this.batchLabel}}</span><progress max={{this.batchProgress.total}} value={{this.batchProgress.done}}></progress></div>{{/if}}<div class="sl049-footer-summary"><div><small>Đã chọn</small><strong>{{this.readySelectionCount}} ô</strong></div>{{#if this.showSelectionPrice}}<div><small>Tổng giá ca dự kiến</small><strong>{{this.selectionPriceLabel}}</strong></div>{{/if}}</div><button class="sl-btn sl-primary" type="button" disabled={{if this.receiveValid false true}} {{on "click" this.receiveBatch}}>{{if this.busy "Đang xử lý…" "✓ Nhận"}} {{this.readySelectionCount}} ô đã chọn</button><small>Không tự thu tiền khi nhận ô.</small>{{#if this.error}}<small role="alert">{{this.error}}</small>{{/if}}</div>{{/if}}
      </section>{{/if}}
      {{#unless this.lockTab}}{{#unless this.receiveTab}}<section class="sl-competition-subpanel"><div class="sl-competition-form"><label>Tìm STT, tên, SĐT hoặc ô<input type="search" value={{this.query}} {{on "input" this.setQuery}} /></label><label>Trạng thái<select {{on "change" this.setFilter}}><option value="all">Tất cả</option><option value="unassigned">Chưa xếp</option><option value="assigned">Đã xếp</option><option value="ready">Chờ nhận</option><option value="received">Đã nhận</option></select></label></div>
        <div class="sl-table-wrap"><table class="sl-table sl-competition-table"><thead><tr><th>STT</th><th>Cần thủ</th><th>Ô / trạng thái</th><th>Thao tác</th></tr></thead><tbody>{{#each this.visible key="id" as |r|}}<tr draggable={{this.orderEditable}} {{on "dragstart" (fn this.dragStart r.id)}} {{on "dragover" this.dragOver}} {{on "drop" (fn this.drop r.id)}} {{on "dragend" this.dragEnd}}><td>{{#if this.listTab}}<strong>{{r.entry_number}}</strong>{{else}}<button class="sl-btn sl052-stt" type="button" disabled={{if r.received_at true this.busy}} {{on "click" (fn this.selectDraw r)}}>{{r.entry_number}}</button>{{/if}}</td><td><strong>{{r.name}}</strong>{{#if r.actual_angler}}<small>Người câu: {{r.actual_angler}}</small>{{/if}}{{#if r.phone}}<small>{{r.phone}}</small>{{/if}}</td><td>{{#if r.seat}}Ô {{r.seat}} · {{/if}}{{r.statusLabel}}</td><td>{{#if this.listTab}}<button type="button" class="sl-btn" disabled={{r.disableUp}} {{on "click" (fn this.shift r.id -1)}}>↑</button><button type="button" class="sl-btn" disabled={{r.disableDown}} {{on "click" (fn this.shift r.id 1)}}>↓</button><button type="button" class="sl-btn" {{on "click" (fn this.toggle r.id)}}>Chi tiết</button>{{else}}<button type="button" class="sl-btn" disabled={{if r.received_at true this.busy}} {{on "click" (fn this.selectDraw r)}}>Xếp ô</button>{{#if r.unreceived}}{{#if r.seat}}<button type="button" class="sl-btn" {{on "click" (fn this.unassign r.id)}}>Gỡ ô</button>{{/if}}{{/if}}{{/if}}</td></tr>
        {{#if r.open}}<tr><td colspan="4">{{#if this.orderEditable}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.moveTo r.id)}}><label>Chuyển đến STT<input name="position" type="number" min="1" max={{this.rows.length}} value={{r.entry_number}} required /></label><button type="submit" class="sl-btn">Chuyển STT</button></form>{{/if}}{{#if r.unreceived}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.edit r.id)}}><label>Tên đăng ký<input name="name" value={{r.registrant}} maxlength="120" required /></label><label>SĐT<input name="phone" value={{r.phone}} maxlength="40" /></label><button type="submit" class="sl-btn">Lưu tên</button></form>{{#if r.seat}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.swap r.id)}}><label>Đổi ô với STT<input name="other_number" type="number" min="1" required /></label><label>Lý do<input name="reason" minlength="3" maxlength="200" required /></label><button type="submit" class="sl-btn">Đổi ô</button></form>{{/if}}<button type="button" class="sl-btn sl-danger-action" {{on "click" (fn this.remove r.id)}}>Xóa suất</button>
        <details><summary>Thông tin tiền cọc / đăng ký cũ</summary><form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.payment r.id)}}><label>Số ca<input name="sessions" type="number" min="1" max="20" value={{r.sessions}} required /></label><label>Cọc (đ)<input name="deposit" type="number" min="0" max="100000000" value={{r.deposit}} required /></label><label>Phí dự kiến<input name="fee_due" type="number" min="0" max="100000000" value={{r.fee_due}} /></label><label>Đã thu ghi chú<input name="recorded_paid" type="number" min="0" max="100000000" value={{r.recorded_paid}} /></label><label>Trạng thái<select name="payment_status" value={{r.payment_status}}><option value="unpaid">Chưa thu</option><option value="deposit">Đã cọc</option><option value="paid">Đã thu đủ</option></select></label><button type="submit" class="sl-btn">Lưu thông tin</button></form></details>{{else}}<small>Suất đã nhận hoặc giải đã kết thúc; không sửa dữ liệu ca tại đây.</small>{{/if}}</td></tr>{{/if}}{{else}}<tr><td colspan="4">Không có suất phù hợp.</td></tr>{{/each}}</tbody></table></div>{{#if this.more}}<button type="button" class="sl-btn" {{on "click" this.showMore}}>Xem thêm 25 suất</button>{{/if}}</section>{{/unless}}{{/unless}}
    </section>
  </template>
}
