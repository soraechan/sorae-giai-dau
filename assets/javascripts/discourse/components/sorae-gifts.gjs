import DateTime from "./sorae-datetime";
import { draftForm, scopeFor, clearDraft } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { compressPhoto } from "../lib/sorae-photo";
import { ajax } from "discourse/lib/ajax";

function groupGiftGrants(grants) {
  const groups = new Map();
  for (const g of grants) {
    if (g.revoked) continue;
    const key=JSON.stringify([g.session_key||"legacy-grant:"+g.id,g.reward,g.program_title]);
    const row=groups.get(key)||{key,seat:g.seat,recipient:g.recipient||g.public_angler,reward:g.reward,program:g.program_title,visitId:g.visit_id,sessionLabel:g.session_label,sessionCa:g.session_ca,grants:[],ids:[],approveIds:[],deliverIds:[],delivered:0,fish:new Set(),time:g.catch_time_label||g.time_label};
    row.grants.push(g);row.ids.push(g.id);
    for(const id of g.fish_ids||[])row.fish.add(id);
    if(g.delivered)row.delivered++;else if(g.approved)row.deliverIds.push(g.id);else row.approveIds.push(g.id);
    groups.set(key,row);
  }
  return [...groups.values()].map(g=>({...g,fishCount:g.fish.size,total:g.ids.length,waiting:g.approveIds.length+g.deliverIds.length})).sort((a,b)=>Number(b.waiting>0)-Number(a.waiting>0)||a.seat-b.seat);
}
export default class Gifts extends Component {
  get draftScope() { return scopeFor(this,this.args.data.id); }
  @tracked editing = false;
  @tracked editingGift=null;
  @tracked scheduleOpen=false;
  @tracked panels={};
  @tracked expandedLogs={};
  @tracked stockKeys={};
  @tracked selectedGroups={};
  @tracked groupModes={};
  @tracked journalStatus="delivered";
  @tracked visibleGroups={};
  @tracked journalSeat="";
  @tracked journalReward="";
  @tracked journalProgram="";
  @tracked journalLimit=3;
  @tracked openJournal={};
  @action toggleJournal(key){this.openJournal={...this.openJournal,[key]:!this.openJournal[key]};}
  requestKeys=new Map();
  @action filterJournal(field,e){this[field]=e.target.value;this.journalLimit=3;}
  @action moreJournal(){this.journalLimit+=10;}
  @action lessJournal(){this.journalLimit=3;}
  @action moreGroups(id){this.visibleGroups={...this.visibleGroups,[id]:(this.visibleGroups[id]||10)+10};}
  @action clearGroups(id){this.selectedGroups={...this.selectedGroups,[id]:{}};}
  @action setGroupMode(id,mode){this.groupModes={...this.groupModes,[id]:mode};this.clearGroups(id);this.visibleGroups={...this.visibleGroups,[id]:10};}
  @action selectAll(gift){this.selectedGroups={...this.selectedGroups,[gift.id]:Object.fromEntries(gift.groups.filter(g=>g.modeIds.length).map(g=>[g.key,[...g.modeIds]]))};}
  @action toggleGroup(id,group,e){const selected={...(this.selectedGroups[id]||{})};if(e.target.checked)selected[group.key]=[...group.modeIds];else delete selected[group.key];this.selectedGroups={...this.selectedGroups,[id]:selected};}
  async batch(id,operation,ids,extra={}) {
    if(this.busy||!ids.length)return;
    const ordered=[...new Set(ids)].sort((a,b)=>a-b);
    const signature=JSON.stringify([id,operation,ordered,extra]);
    const key=this.requestKeys.get(signature)||this.newStockKey();this.requestKeys.set(signature,key);
    if(await this.send("gift-deliver",{gift_id:id,operation,grant_ids:ordered.join(","),request_key:key,...extra})){this.requestKeys.delete(signature);this.clearGroups(id);}
  }
  @action groupApprove(id,g){if(window.confirm("Duyệt "+g.approveIds.length+" phần "+g.reward+" cho lượt ô "+g.seat+" đang hiển thị?"))return this.batch(id,"approve_batch",g.approveIds);}
  @action groupDeliverAll(id,g){if(window.confirm("Xác nhận đã trao "+g.deliverIds.length+" phần "+g.reward+" cho ô "+g.seat+(g.sessionCa?" · "+g.sessionCa:"")+"?"))return this.batch(id,"deliver_batch",g.deliverIds);}
  @action groupDeliver(id,g,e){e.preventDefault();const n=Number(new FormData(e.currentTarget).get("quantity"));if(!Number.isInteger(n)||n<1||n>g.deliverIds.length)return;if(window.confirm("Xác nhận đã trao "+n+" phần "+g.reward+"?"))return this.batch(id,"deliver_batch",[...g.deliverIds].sort((a,b)=>a-b).slice(0,n));}
  @action groupAdjust(id,g,e){e.preventDefault();const d=new FormData(e.currentTarget),delta=Number(d.get("delta")),reason=String(d.get("reason")||"").trim();if(!Number.isInteger(delta)||!delta||!reason)return;if(window.confirm("Điều chỉnh "+delta+" phần "+g.reward+" cho lượt ô "+g.seat+"?"))return this.batch(id,"adjust",g.ids,{delta,reason});}
  @action batchSelected(gift,operation){const selected=gift.groups.filter(g=>g.selected);const ids=selected.flatMap(g=>(operation==="approve_batch"?g.approveIds:g.deliverIds).filter(id=>g.selectedIds.includes(id)));if(ids.length&&window.confirm((operation==="approve_batch"?"Duyệt ":"Xác nhận đã trao ")+ids.length+" phần quà thuộc các lượt đã chọn? Chỉ xử lý các phần đã chọn, không gồm quà mới phát sinh."))return this.batch(gift.id,operation,ids);}
  get journal(){
    const rows=(this.args.data.gifts||[]).flatMap(p=>(p.grants||[]).filter(g=>!this.args.visitId||String(g.visit_id)===String(this.args.visitId)).map(g=>({...g,programId:p.id,key:p.id+":"+g.id,program:g.program_title||p.title,reward:g.reward||p.reward,recipient:g.recipient||g.public_angler,stamp:g.revoked_at||g.delivered_at||g.approved_at||g.registered_at||"",status:g.revoked?"revoked":g.delivered?"delivered":g.approved?"approved":"pending",financePath:g.delivered&&!g.revoked&&this.args.data.manager_pond_id?"/quan-ly-ho-cau?"+new URLSearchParams({pond_id:this.args.data.manager_pond_id,tab:"finance",program_id:this.args.data.id,expense_ref:"gift:"+p.id+":"+g.id,expense_name:(g.program_title||p.title)+" – ô "+g.seat,expense_category:"gift"}).toString():null,quantity:1})));
    for(const g of (this.args.visitId?[]:(this.args.data.spontaneous_gifts||[]))){rows.push({key:"sp:"+g.id,programId:"sp:"+g.id,seat:g.seat,program:g.title,reward:g.delivered_snapshot?.value||g.value||g.title,recipient:g.recipient||g.public_angler,session_label:g.session_label,session_ca:g.session_ca,stamp:g.delivered_at||g.updated_at||g.created_at||"",time_label:g.delivered_at?new Date(g.delivered_at).toLocaleString("vi-VN",{timeZone:"Asia/Ho_Chi_Minh"}):"",quantity:1,delivered_by:g.delivered_by,status:g.cancelled?"revoked":g.delivered?"delivered":"pending"});}
    const labels={delivered:"Đã trao",approved:"Chờ trao",pending:"Chờ duyệt",revoked:"Đã hủy / giảm"};
    const stamp=v=>v?new Date(v).toLocaleString("vi-VN",{timeZone:"Asia/Ho_Chi_Minh"}):"";
    const shortStamp=v=>v?new Date(v).toLocaleString("vi-VN",{timeZone:"Asia/Ho_Chi_Minh",day:"2-digit",month:"2-digit",year:"numeric",hour:"2-digit",minute:"2-digit"}):"";
    return rows.filter(g=>(this.journalStatus==="all"||g.status===this.journalStatus)&&(!this.journalSeat||String(g.seat)===this.journalSeat.trim())&&(!this.journalReward||g.reward?.toLowerCase().includes(this.journalReward.toLowerCase()))&&(!this.journalProgram||g.program?.toLowerCase().includes(this.journalProgram.toLowerCase()))).sort((a,b)=>b.stamp.localeCompare(a.stamp)).map(g=>({...g,statusLabel:labels[g.status],time:stamp(g.stamp)||g.time_label,shortTime:shortStamp(g.stamp)||g.time_label,approvalTime:stamp(g.approved_at),deliveryTime:stamp(g.delivered_at)}));
  }
  get journalGroups(){const groups=new Map();for(const g of this.journal){const key=JSON.stringify([g.programId,g.seat,g.session_key||g.key,g.program,g.reward,g.status]);const row=groups.get(key)||{...g,key,quantity:0,items:[]};row.quantity+=g.quantity;row.items.push(g);groups.set(key,row);}return [...groups.values()];}
  get journalRows(){return this.journalGroups.slice(0,this.journalLimit).map(r=>({...r,expanded:Boolean(this.openJournal[r.key])}));}
  get journalMore(){return this.journalGroups.length>this.journalLimit;}
  get journalExpanded(){return this.journalLimit>3;}
  get rewardTotals(){const counts=new Map();for(const g of this.journal.filter(r=>r.status==="delivered"))counts.set(g.reward,(counts.get(g.reward)||0)+g.quantity);return [...counts].map(([name,count])=>({name,count}));}

  newStockKey(){return globalThis.crypto?.randomUUID?.() || (Date.now().toString(36)+"-"+Math.random().toString(36).slice(2)+"-"+Math.random().toString(36).slice(2));}
  @action toggleSchedule(){this.scheduleOpen=!this.scheduleOpen;}
  @action togglePanel(id,panel){
    this.panels={...this.panels,[id]:this.panels[id]===panel?"":panel};
    if(panel==="stock"&&!this.stockKeys[id])this.stockKeys={...this.stockKeys,[id]:this.newStockKey()};
  }
  @action restoreStockKey(id,e){const key=e.detail.stock_request_key;if(typeof key==="string"&&/^[a-zA-Z0-9-]{16,64}$/.test(key))this.stockKeys={...this.stockKeys,[id]:key};}
  @action toggleLogs(id){this.expandedLogs={...this.expandedLogs,[id]:!this.expandedLogs[id]};}
  @action edit(gift){
    if(this.busy||!gift.can_edit)return;
    this.editingGift=gift;this.dates={start:gift.starts_at,end:gift.ends_at};this.editing=true;
    requestAnimationFrame(()=>document.getElementById("sorae-gift-edit-form")?.scrollIntoView({block:"start",behavior:"smooth"}));
  }
  get editDraftKey(){return this.editingGift?"gift-edit-"+this.editingGift.id:"gift-create";}
  get editVersions(){return [this.editDraftKey];}
  get giftForm(){return this.editingGift||{};}
  get createManual(){return Boolean(this.giftForm.manual);}
  get createStackable(){return this.editingGift?Boolean(this.giftForm.stackable):true;}
  get showAdvancedOnEdit(){return Boolean(this.editingGift&&(this.giftForm.species||this.giftForm.seat_limit||this.createManual||!this.createStackable));}
  @action addStock(id,e){e.preventDefault();return this.send("gift-program",{gift_id:id,operation:"add_stock",stock_delta:new FormData(e.currentTarget).get("stock_delta"),request_key:this.stockKeys[id]},e.currentTarget);}

  @tracked busy = false;
  @tracked error = "";
  @tracked dates={start:"",end:""};
  @tracked recurrenceDraft=null;
  @tracked stockDrafts={};
  @action setDate(name,e){this.dates={...this.dates,[name]:e.target.value};}
  @action setRecurrence(name,e){this.recurrenceDraft={days:this.days,auto:this.auto,...this.recurrenceDraft,[name]:e.target.type==="checkbox"?e.target.checked:e.target.value};}
  @action setStock(id,e){this.stockDrafts={...this.stockDrafts,[id]:e.target.value};}
  get gifts() {
    return (this.args.data?.gifts || []).map((gift) => {
      const grants=[...(gift.grants||[])].sort((a,b)=>b.id-a.id).map(g=>({...g,
        financePath:this.args.manage&&this.args.data.manager_pond_id&&g.delivered?"/quan-ly-ho-cau?"+new URLSearchParams({
          pond_id:this.args.data.manager_pond_id,tab:"finance",program_id:this.args.data.id,expense_ref:"gift:"+gift.id+":"+g.id,
          expense_name:(g.program_title||gift.title)+" – ô "+g.seat,expense_category:"gift"}).toString():null}));
      const scoped=grants.filter(g=>!this.args.visitId||String(g.visit_id)===String(this.args.visitId));
      const mode=this.groupModes[gift.id]||(scoped.some(g=>!g.approved&&!g.delivered&&!g.revoked)?"approve":"deliver");
      const groups=groupGiftGrants(scoped).map(g=>{const selectedIds=this.selectedGroups[gift.id]?.[g.key]||[];const modeIds=mode==="approve"?g.approveIds:mode==="deliver"?g.deliverIds:[];const selected=modeIds.some(id=>selectedIds.includes(id));return {...g,modeIds,selected,selectedIds};}).filter(g=>mode==="all"||g.modeIds.length);
      const selectedCount=groups.filter(g=>g.selected).length;
      const pending=scoped.filter(g=>!g.delivered&&!g.revoked);
      const pendingApproval=Number((this.args.visitId?null:gift.pending_approval)??pending.filter(g=>!g.approved).length);
      const pendingDelivery=Number((this.args.visitId?null:gift.pending_delivery)??pending.filter(g=>g.approved).length);
      return {
        ...gift, draftKey:"gift-stock-"+gift.id, addKey:"gift-add-"+gift.id, stockRequestKey:this.stockKeys[gift.id],
        inputStock:this.stockDrafts[gift.id]??gift.stock??"",
        limitedStock: gift.stock !== null && gift.stock !== undefined,
        hasStockBar: Number(gift.stock) > 0,
        pendingApproval,pendingDelivery,pendingTotal:pendingApproval+pendingDelivery,pendingGrants:pending,
        modeApprove:mode==="approve",modeDeliver:mode==="deliver",modeAll:mode==="all",selectedCount,groups, visibleGroups:groups.slice(0,this.visibleGroups[gift.id]||10), moreGroups:groups.length>(this.visibleGroups[gift.id]||10),
        selectedApproval:groups.filter(g=>g.selected).reduce((n,g)=>n+g.approveIds.filter(id=>g.selectedIds.includes(id)).length,0),
        selectedDelivery:groups.filter(g=>g.selected).reduce((n,g)=>n+g.deliverIds.filter(id=>g.selectedIds.includes(id)).length,0),
        publicGroups:(gift.public_groups||[]).slice(0,this.visibleGroups[gift.id]||10),publicGroupsMore:(gift.public_groups||[]).length>(this.visibleGroups[gift.id]||10),
        latestGrants:this.expandedLogs[gift.id]?scoped:scoped.slice(0,3),moreLogs:scoped.length>3,allLogs:Boolean(this.expandedLogs[gift.id]),
        showStock:this.panels[gift.id]==="stock",showDelivery:this.panels[gift.id]==="deliver"||Boolean(this.args.visitId),showPhoto:this.panels[gift.id]==="photo",
        statusTone:gift.status==="Đang diễn ra"?"active":gift.status==="Sắp diễn ra"?"upcoming":"inactive",
      };
    });
  }

  get days() { return this.recurrenceDraft?.days ?? (this.args.data.recurrence_days || []).join(","); }
  get auto() { return this.recurrenceDraft?.auto ?? Boolean(this.args.data.recurrence_auto); }
  @action saveDays(event) { event.preventDefault(); return this.send("recurrence", {days: new FormData(event.currentTarget).get("days"), auto: new FormData(event.currentTarget).get("auto") || "false"},event.currentTarget); }
  @action async nextOccurrence() {
    if (this.busy || !window.confirm("Tạo chương trình lần kế tiếp theo lịch đã lưu?")) { return; }
    this.busy = true; this.error = "";
    try { const result = await ajax(`/giai-dau/${this.args.data.id}/copy.json`, {type:"POST", data:{next_occurrence:"true",manager_pond_id:this.args.data.manager_pond_id}}); window.location.assign(this.args.data.manager_pond_id?"/quan-ly-ho-cau/giai-dau?pond_id="+encodeURIComponent(this.args.data.manager_pond_id)+"&id="+result.id:result.public_path); }
    catch(e) { this.error = e.jqXHR?.responseJSON?.errors?.join(" ") || "Không tạo được chương trình."; }
    finally { this.busy = false; }
  }
  @action toggle() { if(!this.editing){this.editingGift=null;this.dates={start:this.args.data.starts_at||"",end:this.args.data.ends_at||""};}this.editing = !this.editing; }
  async send(path, data, form) {
    if (this.busy) { return; }
    this.busy = true; this.error = "";
    let saved=false;
    try {
      await ajax(`/giai-dau/${this.args.data.id}/${path}.json`, { type: "POST", data:{...data,...(this.args.data.manager_pond_id?{manager_pond_id:this.args.data.manager_pond_id}:{})} });
      saved=true;
      if(form) clearDraft(form);
      if(path==="gift-program" && (!data.operation||data.operation==="edit")){this.editing=false;this.editingGift=null;}
      if(path==="gift-program"&&data.operation==="add_stock"){this.stockKeys={...this.stockKeys,[data.gift_id]:this.newStockKey()};form?.reset();}
      await this.args.onRefresh();
      if(path==="recurrence")this.recurrenceDraft=null;
      if(path==="gift-program"&&["stock","add_stock"].includes(data.operation)){const next={...this.stockDrafts};delete next[data.gift_id];this.stockDrafts=next;}
    } catch (e) { this.error = saved?"Đã lưu trên máy chủ nhưng chưa đồng bộ giao diện. Kiểm tra lại số liệu trước khi thao tác.":e.jqXHR?.responseJSON?.errors?.join(" ") || "Chưa rõ kết quả lưu. Kiểm tra hoặc thử lại cùng yêu cầu."; }
    finally { this.busy = false; }
    return saved;
  }
  @action save(event) {
    event.preventDefault();
    const data = Object.fromEntries(new FormData(event.currentTarget));
    data.stackable ||= "false";
    if(this.editingGift){data.operation="edit";data.gift_id=this.editingGift.id;}
    return this.send("gift-program", data,event.currentTarget);
  }
  @action stock(id, event) {
    event.preventDefault();
    return this.send("gift-program", { gift_id: id, operation: "stock", stock: new FormData(event.currentTarget).get("stock") },event.currentTarget);
  }
  @action pauseGift(id,operation) {
    if(window.confirm(operation==="pause"?"Tạm dừng tính quà cho cá lên từ bây giờ? Quà đã ghi nhận vẫn được giữ.":"Tiếp tục chương trình quà từ bây giờ? Không truy tính cá lên trong thời gian tạm dừng.")) return this.send("gift-program",{gift_id:id,operation});
  }
  @action stop(id) {
    if (window.confirm("Dừng phát sinh quà mới? Quà đã ghi nhận vẫn được giữ.")) {
      return this.send("gift-program", { gift_id: id, operation: "stop" });
    }
  }
  @action async photo(id,event) {
    const file = event.target.files?.[0]; event.target.value = "";
    if (!file || this.busy) { return; }
    this.error = "";
    try { const result = await compressPhoto(file); return this.send("gift-program",{gift_id:id,operation:"photo",photo_data:result.data}); }
    catch(e) { this.error = e.message || "Không nén được ảnh."; }
  }
  @action removePhoto(id) { if(window.confirm("Gỡ ảnh quà?")) { return this.send("gift-program",{gift_id:id,operation:"remove_photo"}); } }
  @action deliverAll(gift) { const ids=gift.groups.flatMap(g=>g.deliverIds);if(ids.length&&window.confirm("Xác nhận đã trao "+ids.length+" phần quà đã duyệt đang hiển thị?"))return this.batch(gift.id,"deliver_batch",ids); }
  @action grant(gift, grant, operation) { return this.send("gift-deliver", { gift_id: gift, grant_id: grant, operation }); }
  <template>
    <section class="sl-panel sl-gifts" id={{if @preview "sorae-public-gift-section" "sorae-gift-section"}} data-tv-section="awards">
      <div class="sl-section-head"><h2>Rung &amp; tặng quà</h2>
        {{#if @manage}}<div class="sl-gift-tools">{{#if @data.can_delete}}<button type="button" class="sl-btn" title="Lịch lặp chương trình" aria-label="Lịch lặp chương trình" aria-expanded={{this.scheduleOpen}} {{on "click" this.toggleSchedule}}>▦</button>{{/if}}<button type="button" class="sl-btn sl-primary" title={{if this.editing "Đóng biểu mẫu" "Tạo chương trình quà"}} aria-label={{if this.editing "Đóng biểu mẫu" "Tạo chương trình quà"}} {{on "click" this.toggle}}>{{if this.editing "× Đóng" "＋ Tạo chương trình"}}</button></div>{{/if}}
      </div>
      {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
      {{#if @data.can_delete}}{{#if this.scheduleOpen}}
        <div class="sl-gift-editor-panel"><h3>Lịch lặp chương trình</h3>
          <form class="sl-inline-form" {{draftForm this.draftScope "recurrence"}} {{on "submit" this.saveDays}}>
            <label>Ngày lặp (0 = Chủ nhật, 1 = Thứ hai … 6 = Thứ bảy)<input name="days" value={{this.days}} {{on "input" (fn this.setRecurrence "days")}} placeholder="6 hoặc 0,6" /></label>
            <label><input type="checkbox" name="auto" value="true" checked={{this.auto}} {{on "change" (fn this.setRecurrence "auto")}} /> Tự tạo phiên trong ngày lặp</label>
            <button class="sl-btn" type="submit" disabled={{this.busy}}>Lưu lịch</button>
            <button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.nextOccurrence}}>Tạo lần kế tiếp</button>
          </form>
        </div>
      {{/if}}{{/if}}
      {{#if @manage}}{{#if this.editing}}{{#each this.editVersions key="@identity" as |version|}}
        <form class="sl-gift-form sl-gift-editor-panel sl-gift-v38" id="sorae-gift-edit-form" {{draftForm this.draftScope this.editDraftKey true}} {{on "submit" this.save}}>
          <h3>{{if this.editingGift "Chỉnh sửa chương trình quà" "Tạo chương trình quà"}}</h3>{{#if this.editingGift}}<p class="sl-muted">Điều kiện và tên quà mới chỉ áp dụng cho cá lên sau khi lưu. Quà đã ghi nhận giữ nguyên.</p>{{/if}}
          <div class="sl-gift-step"><h4>🎁 Chương trình &amp; phần quà</h4><div class="sl-gift-fields">
          <label>Tên chương trình<input name="title" required maxlength="100" value={{this.giftForm.title}} placeholder="Rung sáng / Lên cá tặng gà" /></label>
          <label>Quà tặng (mô tả)<input name="reward" required maxlength="200" value={{this.giftForm.reward}} placeholder="1 con gà" /></label>
          <label>Số phần quà (trống = không giới hạn)<input name="stock" type="number" min="0" max="10000" value={{this.giftForm.stock}} /></label>
          </div></div>
          <div class="sl-gift-step"><h4>◷ Thời gian</h4><div class="sl-gift-fields">
          <label>Bắt đầu (giờ Việt Nam)<DateTime @name="starts_at" @value={{this.dates.start}} @required={{true}} @onChange={{fn this.setDate "start"}} /></label>
          <label>Kết thúc (giờ Việt Nam)<DateTime @name="ends_at" @value={{this.dates.end}} @required={{true}} @onChange={{fn this.setDate "end"}} /></label>

          </div></div>
          <div class="sl-gift-step"><h4>🐟 Điều kiện nhận quà</h4><div class="sl-gift-fields">
          <label>Trọng lượng tối thiểu (kg, 0 = không cần cân)<input name="min_weight_kg" type="number" min="0" max="1000" step="0.001" value={{if this.editingGift this.giftForm.min_weight_kg "0"}} /></label>
          <label>Số cá đổi một phần quà<input name="fish_per_gift" type="number" min="1" max="3000" value={{if this.editingGift this.giftForm.fish_per_gift "1"}} required /></label>
          </div>
          <details class="sl-gift-advanced" open={{this.showAdvancedOnEdit}}><summary>⚙ Điều kiện nâng cao</summary><div class="sl-gift-fields">
          <label>Loại cá (trống = mọi loại)<input name="species" maxlength="80" value={{this.giftForm.species}} placeholder="Các loại cách nhau bằng dấu phẩy" /></label>
          <label>Giới hạn phần quà mỗi lượt câu (trống = không giới hạn)<input name="seat_limit" type="number" min="1" max="3000" value={{this.giftForm.seat_limit}} /></label>
          <label><input type="checkbox" name="manual" value="true" checked={{this.createManual}} /> Chủ hồ duyệt quà (bỏ chọn = tự động duyệt)</label>
          <label><input type="checkbox" name="stackable" value="true" checked={{this.createStackable}} /> Cho phép cùng cá nhận quà từ chương trình khác</label>
          </div></details></div>
          <button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>✓ Lưu chương trình</button>
        </form>
      {{/each}}{{/if}}{{/if}}
      <div class="sl-gift-grid" data-manager={{@manage}}>
        {{#each this.gifts key="id" as |gift|}}
          {{#if @manage}}
          <article class="sl-gift-card sl-gift-owner">
            <div class="sl-gift-owner-head">
              {{#if gift.photo_url}}<a href={{gift.photo_url}} target="_blank" rel="noopener noreferrer"><img class="sl-gift-thumb" src={{gift.photo_url}} alt="Ảnh phần quà" loading="lazy" /></a>{{else}}<span class="sl-gift-thumb sl-gift-emoji" aria-hidden="true">🎁</span>{{/if}}
              <div class="sl-gift-identity"><h3>{{gift.title}}</h3><span>{{gift.reward}}</span><small>{{gift.fish_per_gift}} cá / phần</small></div>
              <span class="sl-gift-state" data-tone={{gift.statusTone}}>{{gift.status}}</span>
            </div>
            <p class="sl-muted">🕒 {{gift.starts_label}} – {{gift.ends_label}}</p>
            <div class="sl-gift-stock-panel">
              <span>Quà còn khả dụng</span>
              <strong>{{if gift.limitedStock gift.remaining "Không giới hạn"}}</strong>
              {{#if gift.hasStockBar}}<progress class="sl-gift-progress" aria-label="Số phần quà đã ghi nhận" max={{gift.stock}} value={{gift.allocated}}></progress>{{/if}}
              <div class="sl-gift-metrics sl-gift-owner-metrics">
                <div><span>Tổng số</span><strong>{{if gift.limitedStock gift.stock "∞"}}</strong></div>
                <div><span>Chờ duyệt</span><strong>{{gift.pendingApproval}}</strong></div>
                <div><span>Chờ trao</span><strong>{{gift.pendingDelivery}}</strong></div>
                <div><span>Đã trao</span><strong>{{gift.delivered}}</strong></div>
              </div>
            </div>
            <div class="sl-gift-actions">
              <button class="sl-btn" type="button" disabled={{this.busy}} aria-expanded={{gift.showStock}} {{on "click" (fn this.togglePanel gift.id "stock")}}>+ Bổ sung quà</button>
              <button class="sl-btn sl-primary" type="button" disabled={{this.busy}} aria-expanded={{gift.showDelivery}} {{on "click" (fn this.togglePanel gift.id "deliver")}}>Trao quà ({{gift.pendingTotal}})</button>
              <button class="sl-btn" type="button" disabled={{this.busy}} aria-expanded={{gift.showPhoto}} {{on "click" (fn this.togglePanel gift.id "photo")}}>▧ Ảnh quà</button>
              <button class="sl-btn" type="button" disabled={{if gift.can_edit this.busy true}} title="Chỉnh sửa chương trình quà" {{on "click" (fn this.edit gift)}}>✎ Chỉnh sửa</button>
              {{#if gift.can_pause}}<button class="sl-btn sl-gift-stop" type="button" disabled={{this.busy}} {{on "click" (fn this.pauseGift gift.id "pause")}}>Ⅱ Tạm dừng</button>{{/if}}
              {{#if gift.can_resume}}<button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.pauseGift gift.id "resume")}}>▶ Tiếp tục tặng quà</button>{{/if}}
            </div>
            {{#unless gift.can_edit}}<small class="sl-muted">Chương trình không thể chỉnh sửa.</small>{{/unless}}
            {{#if gift.showStock}}
              <div class="sl-gift-editor-panel">
                {{#if gift.limitedStock}}<form class="sl-inline-form" {{draftForm this.draftScope gift.addKey true}} {{on "sorae-restore" (fn this.restoreStockKey gift.id)}} {{on "submit" (fn this.addStock gift.id)}}>
                  <input type="hidden" name="stock_request_key" value={{gift.stockRequestKey}} />
                  <label>Số phần quà bổ sung<input name="stock_delta" type="number" min="1" max="10000" required placeholder="Ví dụ: 20" /></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Bổ sung</button>
                </form>{{/if}}
                <form class="sl-inline-form" {{draftForm this.draftScope gift.draftKey true}} {{on "submit" (fn this.stock gift.id)}}>
                  <label>Tổng số quà (trống = không giới hạn)<input name="stock" type="number" min={{gift.allocated}} max="10000" value={{gift.inputStock}} {{on "input" (fn this.setStock gift.id)}} /></label><button class="sl-btn" type="submit" disabled={{this.busy}}>Cập nhật tổng</button>
                </form>
              </div>
            {{/if}}
            {{#if gift.showPhoto}}<div class="sl-gift-editor-panel"><label>Ảnh quà (tùy chọn)<input type="file" accept="image/*" disabled={{this.busy}} {{on "change" (fn this.photo gift.id)}} /></label>{{#if gift.photo_url}}<button class="sl-btn" type="button" {{on "click" (fn this.removePhoto gift.id)}} disabled={{this.busy}}>Gỡ ảnh</button>{{/if}}</div>{{/if}}
            {{#if gift.showDelivery}}
              <div class="sl-gift-work sl-gift-work-compact">
                <div class="sl-section-head"><h4>Quà theo lượt câu</h4></div>
                <div class="sl-gift-tabs" role="group" aria-label="Lọc trạng thái quà">
                  <button type="button" class="sl-btn" data-state="pending" aria-pressed={{gift.modeApprove}} {{on "click" (fn this.setGroupMode gift.id "approve")}}>◷ Chờ duyệt <b>{{gift.pendingApproval}}</b></button>
                  <button type="button" class="sl-btn" data-state="approved" aria-pressed={{gift.modeDeliver}} {{on "click" (fn this.setGroupMode gift.id "deliver")}}>🎁 Chờ trao <b>{{gift.pendingDelivery}}</b></button>
                  <button type="button" class="sl-btn" aria-pressed={{gift.modeAll}} {{on "click" (fn this.setGroupMode gift.id "all")}}>Tất cả</button>
                </div>
                {{#if gift.groups.length}}{{#unless gift.modeAll}}
                  <div class="sl-gift-bulk sl-gift-selection">
                    <button class="sl-btn sl-gift-select-all" type="button" disabled={{this.busy}} {{on "click" (fn this.selectAll gift)}}>☑ Chọn tất cả ({{gift.groups.length}})</button>
                    {{#if gift.selectedCount}}<button class="sl-btn" type="button" {{on "click" (fn this.clearGroups gift.id)}}>Bỏ chọn</button><small>{{gift.selectedCount}} nhóm đã chọn</small>{{/if}}
                    {{#if gift.modeApprove}}<button class="sl-btn sl-primary" type="button" disabled={{if gift.selectedApproval this.busy true}} {{on "click" (fn this.batchSelected gift "approve_batch")}}>✓ Duyệt hàng loạt{{#if gift.selectedApproval}} ({{gift.selectedApproval}}){{/if}}</button>{{else}}<button class="sl-btn sl-primary" type="button" disabled={{if gift.selectedDelivery this.busy true}} {{on "click" (fn this.batchSelected gift "deliver_batch")}}>🎁 Trao hàng loạt{{#if gift.selectedDelivery}} ({{gift.selectedDelivery}}){{/if}}</button>{{/if}}
                  </div>
                {{/unless}}{{/if}}
                <div class="sl-gift-compact-list">
                {{#each gift.visibleGroups key="key" as |g|}}
                  <article class="sl-gift-visit sl-gift-visit-compact">
                    <div class="sl-gift-visit-line" data-selectable={{if gift.modeAll "false" "true"}}>
                      {{#unless gift.modeAll}}<input class="sl-gift-check" aria-label="Chọn ô {{g.seat}} {{g.sessionCa}}" type="checkbox" checked={{g.selected}} {{on "change" (fn this.toggleGroup gift.id g)}} />{{/unless}}
                      <div class="sl-gift-seat"><strong>Ô {{g.seat}}</strong>{{#if g.sessionCa}}<small>{{g.sessionCa}}</small>{{/if}}</div>
                      <div class="sl-gift-visit-info"><b>{{g.total}} phần · {{g.reward}}</b>{{#if g.recipient}}<small>{{g.recipient}}</small>{{/if}}<small>{{g.time}} · {{g.fishCount}} cá</small></div>
                      <div class="sl-gift-quick-actions">
                        {{#if g.approveIds.length}}<button class="sl-btn" data-tone="pending" type="button" disabled={{this.busy}} {{on "click" (fn this.groupApprove gift.id g)}}>✓ Duyệt {{g.approveIds.length}}</button>{{/if}}
                        {{#if g.deliverIds.length}}<button class="sl-btn" data-tone="approved" type="button" disabled={{this.busy}} {{on "click" (fn this.groupDeliverAll gift.id g)}}>🎁 Trao {{g.deliverIds.length}}</button>{{/if}}
                        {{#if g.delivered}}<small data-state="delivered">✓ Đã trao {{g.delivered}}</small>{{/if}}
                      </div>
                    </div>
                    <details class="sl-gift-visit-detail"><summary>Chi tiết / chỉnh số lượng</summary>
                      {{#if g.sessionLabel}}<small>{{g.sessionLabel}}</small>{{/if}}
                      <div class="sl-gift-visit-stats"><span data-state="pending">Chờ duyệt: {{g.approveIds.length}}</span><span data-state="approved">Chờ trao: {{g.deliverIds.length}}</span><span data-state="delivered">Đã trao: {{g.delivered}}</span></div>
                      {{#if g.deliverIds.length}}<form class="sl-gift-inline" {{on "submit" (fn this.groupDeliver gift.id g)}}><label>Số trao<input type="number" name="quantity" required min="1" max={{g.deliverIds.length}} value={{g.deliverIds.length}} /></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Trao theo số lượng</button></form>{{/if}}
                      <form class="sl-gift-inline" {{on "submit" (fn this.groupAdjust gift.id g)}}><label>Tăng / giảm (+/−)<input name="delta" type="number" min="-1000" max="1000" required placeholder="+1 / -1" /></label><label>Lý do<input name="reason" minlength="3" maxlength="200" required /></label><button class="sl-btn" type="submit" disabled={{this.busy}}>Lưu điều chỉnh</button></form>
                      <ul class="sl-gift-owner-list">{{#each g.grants key="id" as |r|}}<li><div><strong>{{r.reward}} · {{if r.catch_time_label r.catch_time_label r.time_label}}</strong><small>{{#if r.manual_adjustment}}Điều chỉnh thủ công{{else}}{{r.fish_count}} cá{{/if}}</small></div>{{#if r.delivered}}<span>Đã trao</span>{{else if r.approved}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.grant gift.id r.id "deliver")}}>Đã trao 1</button>{{else}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.grant gift.id r.id "approve")}}>Duyệt 1</button>{{/if}}</li>{{/each}}</ul>
                    </details>
                  </article>
                {{else}}<p class="sl-gift-empty">{{if gift.modeAll "Chưa có quà của lượt câu này." "✓ Không có quà cần xử lý ở trạng thái này."}}</p>{{/each}}
                {{#if gift.moreGroups}}<button type="button" class="sl-btn" {{on "click" (fn this.moreGroups gift.id)}}>Xem thêm lượt câu</button>{{/if}}</div>
              </div>
            {{/if}}
          </article>
          {{else}}
          <article class="sl-gift-card sl-public-gift-v47">
            <div class="sl-section-head"><h3>{{gift.title}}</h3><span>{{gift.status}}</span></div>
            <p><strong>{{gift.reward}}</strong></p>
            {{#if gift.photo_url}}<a href={{gift.photo_url}} target="_blank" rel="noopener noreferrer"><img class="sl-gift-photo" src={{gift.photo_url}} alt="Ảnh phần quà" loading="lazy" /></a>{{/if}}
            {{#if @data.display.schedule}}<p class="sl-muted">{{gift.starts_label}} – {{gift.ends_label}}</p>{{/if}}
            {{#if @data.display.gift_stock}}
            {{#if gift.limitedStock}}
              <div class="sl-gift-metrics">
                <div><span>Còn lại</span><strong class="sl-gift-remaining">{{gift.remaining}} / {{gift.stock}}</strong></div>
                <div><span>Đã ghi nhận</span><strong>{{gift.allocated}}</strong></div>
                <div><span>Đã trao</span><strong>{{gift.delivered}}</strong></div>
              </div>
              {{#if gift.hasStockBar}}<progress class="sl-gift-progress" aria-label="Số phần quà đã ghi nhận" max={{gift.stock}} value={{gift.allocated}}></progress>{{/if}}
              <p class="sl-muted">Đã ghi nhận {{gift.allocated}} phần · Chờ duyệt {{gift.pendingApproval}} · Chờ trao {{gift.pendingDelivery}}</p>
            {{else}}
              <div class="sl-gift-metrics">
                <div><span>Đã ghi nhận</span><strong class="sl-gift-remaining">{{gift.allocated}}</strong></div>
                <div><span>Đã trao</span><strong>{{gift.delivered}}</strong></div>
              </div>
              <p class="sl-muted">Không giới hạn số phần quà · Chờ duyệt {{gift.pendingApproval}} · Chờ trao {{gift.pendingDelivery}}</p>
            {{/if}}
            {{/if}}
            {{#if @data.display.gift_history}}
            {{#if @data.display.gift_stock}}{{#if gift.publicGroups.length}}
              <div class="sl-public-gift-groups"><h4>Quà theo ô / ca câu</h4>
                {{#each gift.publicGroups as |g|}}
                  <details class="sl-public-gift-group"><summary><span class="sl-gift-seat"><strong>Ô {{g.seat}}</strong>{{#if g.session_ca}}<small>{{g.session_ca}}</small>{{/if}}</span><span class="sl-public-gift-info"><strong>{{g.quantity}} phần · {{g.reward}}</strong><small>Đã trao {{g.delivered}} · Chờ trao {{g.pending_delivery}}</small></span><span class="sl-public-chevron" aria-hidden="true"></span></summary><div class="sl-public-gift-group-detail">{{#if g.session_label}}<small>{{g.session_label}}</small>{{/if}}<small>{{g.program_title}}</small></div></details>
                {{/each}}
                {{#if gift.publicGroupsMore}}<button class="sl-btn" type="button" {{on "click" (fn this.moreGroups gift.id)}}>Xem thêm ô / ca câu</button>{{/if}}
                <small class="sl-muted">Tổng theo ô gồm các phần đã duyệt; số chờ duyệt hiển thị ở tổng chương trình.</small>
              </div>
            {{/if}}{{/if}}
            <details class="sl-gift-grants"><summary>Nhật ký quà tặng chi tiết</summary>
            <ul class="sl-gift-list">
              {{#each gift.latestGrants key="id" as |g|}}
                <li>Ô {{g.seat}}{{#if g.session_ca}} · {{g.session_ca}}{{/if}}{{#if g.public_angler}} · {{g.public_angler}}{{/if}} · {{g.reward}}{{#if g.time_label}} · {{g.time_label}}{{/if}} · {{if g.delivered "Đã trao" (if g.approved "Chờ trao" "Chờ duyệt")}}
                </li>
              {{/each}}
            </ul>{{#if gift.moreLogs}}<button type="button" class="sl-btn" {{on "click" (fn this.toggleLogs gift.id)}}>{{if gift.allLogs "Thu gọn" "Xem thêm"}}</button>{{/if}}
            </details>{{/if}}
          </article>
          {{/if}}
        {{else}}<p class="sl-muted">Chưa có chương trình quà.</p>{{/each}}
      </div>
      {{#if @manage}}<section class="sl-gift-journal sl-gift-journal-compact">
        <div class="sl-gift-journal-head"><h3>🎁 Nhật ký tặng quà</h3></div>
        <details class="sl-gift-filter"><summary>⌕ Bộ lọc nhật ký</summary><div class="sl-gift-journal-filters"><label>Trạng thái<select value={{this.journalStatus}} {{on "change" (fn this.filterJournal "journalStatus")}}><option value="delivered">Đã trao</option><option value="pending">Chờ duyệt</option><option value="approved">Chờ trao</option><option value="revoked">Đã hủy / giảm</option><option value="all">Tất cả</option></select></label><label>Ô<input type="number" min="1" value={{this.journalSeat}} {{on "input" (fn this.filterJournal "journalSeat")}} /></label><label>Tên quà<input value={{this.journalReward}} {{on "input" (fn this.filterJournal "journalReward")}} /></label><label>Chương trình<input value={{this.journalProgram}} {{on "input" (fn this.filterJournal "journalProgram")}} /></label></div></details>
        <div class="sl-gift-bulk sl-gift-journal-totals">{{#each this.rewardTotals key="name" as |r|}}<span>{{r.name}}: <b>{{r.count}} phần</b></span>{{/each}}</div>
        <div class="sl-gift-journal-rows">{{#each this.journalRows key="key" as |r|}}
          <article class="sl-gift-journal-entry">
          <button class="sl-gift-journal-trigger" type="button" aria-expanded={{r.expanded}} {{on "click" (fn this.toggleJournal r.key)}}>
            <span class="sl-gift-seat"><strong>Ô {{r.seat}}</strong>{{#if r.session_ca}}<small>{{r.session_ca}}</small>{{/if}}</span>
            <span class="sl-gift-journal-info"><b>{{r.quantity}} phần · {{r.reward}}</b>{{#if r.recipient}}<small>{{r.recipient}}</small>{{/if}}<small>{{r.shortTime}}</small></span>
            <span class="sl-gift-journal-end"><span class="sl-gift-log-state" data-state={{r.status}}>{{r.statusLabel}}</span><span class="sl-gift-chevron" aria-hidden="true">{{if r.expanded "⌄" "›"}}</span></span>
          </button>
          {{#if r.expanded}}<p class="sl-gift-program-line">{{r.program}}</p>
          {{#if r.session_label}}<p class="sl-session-label">{{r.session_label}}</p>{{/if}}
          <ul class="sl-gift-owner-list">{{#each r.items key="key" as |item|}}<li><div><strong>{{item.reward}} · {{item.statusLabel}}</strong><small>{{#if item.catch_time_label}}Lên cá {{item.catch_time_label}} · {{/if}}{{item.time}}{{#if item.approvalTime}} · Duyệt {{item.approvalTime}}{{#if item.approved_by}} @{{item.approved_by}}{{/if}}{{/if}}{{#if item.deliveryTime}} · Trao {{item.deliveryTime}}{{#if item.delivered_by}} @{{item.delivered_by}}{{/if}}{{/if}}</small></div>{{#if item.financePath}}<a class="sl-btn" href={{item.financePath}}>Ghi chi</a>{{/if}}</li>{{/each}}</ul>{{/if}}</article>
        {{else}}<p class="sl-gift-empty">Chưa có quà phù hợp.</p>{{/each}}</div>
        <div class="sl-gift-journal-footer">{{#if this.journalMore}}<button class="sl-btn" type="button" {{on "click" this.moreJournal}}>Xem thêm ({{this.journalGroups.length}} nhóm)</button>{{/if}}{{#if this.journalExpanded}}<button class="sl-btn" type="button" {{on "click" this.lessJournal}}>Thu gọn</button>{{/if}}</div>
      </section>{{/if}}
    </section>
  </template>
}
