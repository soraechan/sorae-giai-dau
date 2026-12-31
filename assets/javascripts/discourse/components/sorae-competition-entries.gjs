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
const endOf=(start,minutes)=>{const t=Date.parse(start+"+07:00");return Number.isFinite(t)&&minutes>0?new Date(t+minutes*60000+7*3600000).toISOString().slice(0,16):"";};
export default class CompetitionEntries extends Component {
  @tracked busy=false; @tracked error=""; @tracked notice="";
  @tracked tab="list"; @tracked query=""; @tracked filter="all"; @tracked limit=25;
  @tracked selected=null; @tracked lockText=null; @tracked importText=""; @tracked preview=false;
  @tracked drawNumber=""; @tracked drawSeat=""; @tracked managerState=null;
  @tracked planId=""; @tracked start=localNow(); @tracked hours="5"; @tracked configs={}; @tracked excludedIds=[];
  @tracked dragId=null;
  get rows(){return this.args.data.competition_entries||[];}
  get preStart(){return this.args.data.status==="open";}
  get editable(){return this.preStart||this.args.data.status==="running";}
  get orderEditable(){return this.preStart&&!this.args.data.entry_order_locked_at&&!this.rows.some(r=>r.seat||r.received_at);}
  get locked(){return this.lockText??(this.args.data.excluded_seats||[]).join(", ");}
  get lockMap(){const parsed=parseLockText(this.locked,this.args.data.capacity)||[];return Array.from({length:this.args.data.capacity},(_,i)=>({n:i+1,locked:parsed.includes(i+1),disabled:!this.preStart||(this.args.data.protected_seats||[]).includes(i+1)||this.busy}));}
  get summary(){return {assigned:this.rows.filter(r=>r.seat).length,unassigned:this.rows.filter(r=>!r.seat).length,received:this.rows.filter(r=>r.received_at).length,waiting:this.ready.length};}
  get remainingSlots(){return Math.max(0,(this.args.data.competition_capacity??this.args.data.capacity)-this.rows.length);}
  get ready(){return this.rows.filter(r=>r.seat&&!r.received_at);}
  get managerPath(){const pond=this.args.pondId||this.args.data.manager_pond_id;return pond?"/quan-ly-ho-cau/ponds/"+encodeURIComponent(pond):null;}
  get canManagerBatch(){return Boolean(this.managerPath&&this.args.data.manager_batch_supported);}
  get plans(){return (this.managerState?.plans||[]).filter(p=>p.active);}
  get defaultPlans(){return this.plans.map(p=>({...p,selected:String(p.id)===String(this.planId)}));}
  get nextDraw(){return this.rows.find(r=>!r.seat&&!r.received_at)?.entry_number||"";}
  get drawValue(){return this.drawNumber||this.nextDraw;}
  get drawRow(){return this.rows.find(r=>String(r.entry_number)===String(this.drawValue));}
  get drawMap(){return Array.from({length:this.args.data.capacity},(_,i)=>{const n=i+1,r=this.rows.find(x=>x.seat===n),locked=(this.args.data.excluded_seats||[]).includes(n),protectedSeat=(this.args.data.protected_seats||[]).includes(n);return {n,stt:r?.entry_number,selected:String(this.drawSeat)===String(n),state:locked?"locked":r?"assigned":protectedSeat?"protected":"empty",disabled:this.busy||locked||Boolean(r&&r.id!==this.drawRow?.id)||protectedSeat&&!r||Boolean(this.drawRow?.received_at)};});}
  get parsed(){return this.importText.split(/\r?\n/).map(x=>x.trim()).filter(Boolean).map(line=>{const bits=line.split("|");const m=bits[0].replace(/^\d+[.)]\s*/,"").match(/^(.*?)[ _-]+(0[0-9xX. _-]{8,14})$/);const name=(m?m[1]:bits[0]).replace(/^\d+[.)]\s*/,"").replace(/(?:✅\s*)+$/,"").trim();const phone=bits[1]?.trim()||m?.[2]?.trim()||"";const qty=bits.length>5?Number(bits[5])||1:1;return {name,phone,qty};});}
  get importCount(){return this.parsed.reduce((n,r)=>n+r.qty,0);}
  get importValid(){return this.importCount>0&&this.importCount<=this.remainingSlots&&this.parsed.every(r=>r.name&&Number.isInteger(r.qty)&&r.qty>0);}
  get filtered(){const q=this.query.trim().toLowerCase();return this.rows.filter(r=>(this.filter==="all"||this.filter==="assigned"&&r.seat||this.filter==="received"&&r.received_at||this.filter==="unassigned"&&!r.seat||this.filter==="ready"&&r.seat&&!r.received_at)&&[r.entry_number,"stt "+r.entry_number,r.name,r.actual_angler,r.phone,r.seat,"ô "+r.seat].some(v=>String(v??"").toLowerCase().includes(q)));}
  get visible(){return this.filtered.slice(0,this.limit).map(r=>({...r,open:this.selected===r.id,unreceived:!r.received_at&&this.editable,disableUp:!this.orderEditable||this.busy||this.rows[0]?.id===r.id,disableDown:!this.orderEditable||this.busy||this.rows.at(-1)?.id===r.id,registrant:r.registrant_name||r.name,paymentLabel:({unpaid:"Chưa ghi thu",deposit:"Đã ghi cọc",paid:"Đã ghi đủ"})[r.payment_status],statusLabel:r.received_at?"Đã nhận":r.seat?"Đã xếp":"Chưa xếp"}));}
  get more(){return this.filtered.length>this.limit;}
  get receiveRows(){return this.ready.map(r=>{const config=this.configs[r.id]||{},planId=config.planId??this.planId,plan=this.plans.find(p=>String(p.id)===String(planId)),start=config.start??this.start,hours=config.hours??this.hours,minutes=this.args.data.manager_managed?plan?.minutes:Number(hours)*60;return {...r,checked:!this.excludedIds.includes(r.id),planId,plans:this.plans.map(p=>({...p,selected:String(p.id)===String(planId)})),start,hours,actual:config.name??"",end:endOf(start,minutes),minutes};});}
  get selectedReceive(){return this.receiveRows.filter(r=>r.checked);}
  get receiveValid(){return this.editable&&!this.busy&&(!this.args.data.manager_managed||this.canManagerBatch&&this.managerState)&&this.selectedReceive.length>0&&this.selectedReceive.every(r=>r.end&&r.start&&r.minutes>0&&r.minutes<=10080&&(!this.args.data.manager_managed||r.planId));}
  get selectAll(){return this.ready.length>0&&!this.excludedIds.some(id=>this.ready.some(r=>r.id===id));}
  get listTab(){return this.tab==="list";} get lockTab(){return this.tab==="lock";} get drawTab(){return this.tab==="draw";} get receiveTab(){return this.tab==="receive";}
  @action openSection(tab){this.tab=tab==="sorae-competition-lock"?"lock":tab;this.query="";this.filter="all";this.limit=25;if(this.receiveTab&&this.canManagerBatch&&!this.managerState)this.loadPlans();}
  @action setQuery(e){this.query=e.target.value;this.limit=25;} @action setFilter(e){this.filter=e.target.value;this.limit=25;}
  @action showMore(){this.limit+=25;} @action toggle(id){this.selected=this.selected===id?null:id;}
  @action setLock(e){this.lockText=e.target.value;} @action setImport(e){this.importText=e.target.value;this.preview=false;}
  @action showPreview(){this.preview=true;} @action setDraw(e){this.drawNumber=e.target.value;}
  @action setDrawSeat(e){this.drawSeat=e.target.value;} @action chooseDrawSeat(n){this.drawSeat=String(n);}
  @action selectDraw(r){this.drawNumber=String(r.entry_number);this.drawSeat=r.seat?String(r.seat):"";}
  @action toggleLock(n){const parsed=parseLockText(this.locked,this.args.data.capacity);if(!parsed){this.error="Sửa khoảng ô không hợp lệ trước.";return;}this.lockText=(parsed.includes(n)?parsed.filter(x=>x!==n):[...parsed,n].sort((a,b)=>a-b)).join(", ");}
  async post(endpoint,data){if(this.busy)return false;this.busy=true;this.error="";this.notice="";try{await ajax("/giai-dau/"+this.args.data.id+"/"+endpoint+".json",{type:"POST",data});await this.args.onRefresh();return true;}catch(e){this.error=e?.jqXHR?.responseJSON?.errors?.join(". ")||e?.responseJSON?.errors?.join(". ")||e.message||"Không lưu được";return false;}finally{this.busy=false;}}
  @action async saveLocks(e){e.preventDefault();if(!parseLockText(this.locked,this.args.data.capacity)){this.error="Khoảng ô không hợp lệ.";return;}if(await this.post("competition-setup",{excluded_seats:this.locked}))this.lockText=null;}
  @action async importRows(){if(this.importValid&&await this.post("entries",{operation:"import",entries_text:this.importText})){this.importText="";this.preview=false;this.notice="Đã thêm danh sách.";}}
  @action async add(e){e.preventDefault();const form=e.currentTarget;if(await this.post("entries",{operation:"add",...Object.fromEntries(new FormData(form)),quantity:"1"}))form.reset();}
  @action publicList(){const enabled=!this.args.data.public_entry_list;if(!enabled||window.confirm("Công khai STT, tên và ô theo quyền riêng tư hiện có?"))return this.post("entries",{operation:"public_list",enabled:String(enabled)});}
  @action lockOrder(){return this.post("entries",{operation:"lock_order",enabled:String(!this.args.data.entry_order_locked_at)});}
  async move(id,position){if(!this.orderEditable||this.busy)return;const ids=this.rows.map(r=>r.id),from=ids.indexOf(id);if(from<0||!Number.isInteger(position)||position<0||position>=ids.length)return;ids.splice(from,1);ids.splice(position,0,id);return this.post("entries",{operation:"reorder",entry_ids:ids.join(",")});}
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
  @action async quickAssign(e){e.preventDefault();const form=e.currentTarget;if(await this.post("entries",{operation:"assign",entry_number:this.drawValue,seat:this.drawSeat})){this.drawNumber="";this.drawSeat="";form.elements.seat.focus();}}
  @action async loadPlans(){if(!this.managerPath||this.busy)return;this.busy=true;try{this.managerState=await ajax(this.managerPath+".json");if(!this.planId)this.planId=String(this.plans[0]?.id||"");}catch(e){this.error="Không tải được gói ca Manager.";}finally{this.busy=false;}}
  @action setDefault(field,e){this[field]=e.target.value;}
  @action applyDefaults(){this.configs=Object.fromEntries(Object.entries(this.configs).map(([id,c])=>[id,this.excludedIds.includes(Number(id))?c:{name:c.name}]));}
  @action setConfig(id,field,e){this.configs={...this.configs,[id]:{...this.configs[id],[field]:e.target.value}};}
  @action selectReceive(id,e){this.excludedIds=e.target.checked?this.excludedIds.filter(n=>n!==id):[...new Set([...this.excludedIds,id])];}
  @action toggleAll(e){this.excludedIds=e.target.checked?[]:this.ready.map(r=>r.id);}
  @action async receiveBatch(){
    if(!this.receiveValid||!window.confirm("Nhận "+this.selectedReceive.length+" ô theo giờ và gói ca đã chọn? Không tự thu tiền."))return;
    const selected=this.selectedReceive;this.busy=true;this.error="";this.notice="";let done=0;
    try{
      for(let i=0;i<selected.length;i+=25){const chunk=selected.slice(i,i+25);
        if(this.args.data.manager_managed){
          this.managerState=await ajax(this.managerPath+"/command.json",{type:"POST",data:{operation:"receive_competition_batch",revision:this.managerState.profile.revision,request_key:crypto.randomUUID(),payload:JSON.stringify({tournament_id:this.args.data.id,entries:chunk.map(r=>({id:r.id,plan_id:Number(r.planId),started_at:r.start,name:r.actual}))})}});
        }else await ajax("/giai-dau/"+this.args.data.id+"/entries.json",{type:"POST",data:{operation:"receive_batch",entry_numbers:chunk.map(r=>r.entry_number).join(","),receive_settings:JSON.stringify(chunk.map(r=>({id:r.id,started_at:r.start,ends_at:r.end,name:r.actual}))) }});
        done+=chunk.length;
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
      {{#if this.lockTab}}<section id="sorae-competition-lock" class="sl-competition-subpanel"><h3>Khóa ô câu</h3><form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.saveLocks}}><div class="sl-lock-map">{{#each this.lockMap key="n" as |s|}}<button type="button" data-locked={{s.locked}} disabled={{s.disabled}} aria-pressed={{s.locked}} {{on "click" (fn this.toggleLock s.n)}}>{{s.n}}</button>{{/each}}</div>{{#if this.preStart}}<label>Ô không thi đấu<input value={{this.locked}} {{on "input" this.setLock}} placeholder="1, 5-10" /></label><button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>Lưu ô khóa</button>{{else}}<p>Đã bắt đầu giải, không thay đổi khóa ô.</p>{{/if}}</form></section>{{/if}}
      {{#if this.listTab}}<section class="sl-competition-subpanel"><h3>Danh sách đăng ký · Còn {{this.remainingSlots}} suất</h3>
        {{#if this.editable}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.add}}><label>Tên người đăng ký<input name="name" maxlength="120" required /></label><label>SĐT (tùy chọn)<input name="phone" maxlength="40" /></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Thêm suất</button></form>
        <details><summary>Nhập danh sách hàng loạt</summary><div class="sl-competition-form"><label>Mỗi dòng: tên - SĐT (tùy chọn)<textarea rows="6" value={{this.importText}} {{on "input" this.setImport}} placeholder="Anh Cường Phú Thọ - 09xxxxxxxx"></textarea></label><button type="button" class="sl-btn" {{on "click" this.showPreview}}>Xem trước</button></div>{{#if this.preview}}<p>{{this.importCount}} suất · Còn {{this.remainingSlots}} ô</p>{{#each this.parsed as |r|}}<p>{{r.name}}{{#if r.phone}} · {{r.phone}}{{/if}} · {{r.qty}} suất</p>{{/each}}<button class="sl-btn sl-primary" type="button" disabled={{if this.importValid this.busy true}} {{on "click" this.importRows}}>Nhập danh sách</button>{{/if}}</details>
        {{#if @data.can_manage_privacy}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.publicList}}>{{if @data.public_entry_list "Tắt công khai danh sách" "Bật công khai danh sách"}}</button>{{/if}}
        {{#if this.preStart}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.lockOrder}}>{{if @data.entry_order_locked_at "Mở chỉnh sửa STT" "Chốt STT"}}</button>{{/if}}{{/if}}
      </section>{{/if}}
      {{#if this.drawTab}}<section class="sl-competition-subpanel"><h3>Xếp ô bốc thăm thủ công</h3><div class="sl-lock-map sl-draw-map">{{#each this.drawMap key="n" as |s|}}<button type="button" data-state={{s.state}} aria-pressed={{s.selected}} disabled={{s.disabled}} {{on "click" (fn this.chooseDrawSeat s.n)}}>{{s.n}}{{#if s.stt}}<small>STT {{s.stt}}</small>{{/if}}</button>{{/each}}</div><p class="sl-muted">Ô xanh: đã xếp · Ô đỏ: khóa · Ô xám: đã có dữ liệu</p>{{#if this.editable}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.quickAssign}}><label>STT<input name="entry_number" type="number" min="1" value={{this.drawValue}} {{on "input" this.setDraw}} required /></label><label>Số ô bốc<input name="seat" type="number" min="1" max={{@data.capacity}} value={{this.drawSeat}} {{on "input" this.setDrawSeat}} required /></label><button class="sl-btn sl-primary" disabled={{this.busy}} type="submit">Lưu &amp; tiếp theo</button></form>{{/if}}</section>{{/if}}
      {{#if this.receiveTab}}<section class="sl-competition-subpanel"><h3>Nhận ô · {{this.ready.length}} suất sẵn sàng</h3>{{#if this.editable}}
        {{#if @data.manager_managed}}{{#if this.canManagerBatch}}{{#unless this.managerState}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.loadPlans}}>Tải gói ca Manager</button>{{/unless}}{{else}}<p>Chủ hồ nhận ô trong Manager.</p>{{/if}}{{/if}}
        <div class="sl-competition-form"><label>Giờ vào chung<input type="datetime-local" value={{this.start}} {{on "input" (fn this.setDefault "start")}} /></label>{{#if @data.manager_managed}}<label>Gói ca mặc định<select {{on "change" (fn this.setDefault "planId")}}><option value="">Chọn gói ca</option>{{#each this.defaultPlans as |p|}}<option value={{p.id}} selected={{p.selected}}>{{p.name}} · {{p.minutes}} phút · {{p.price}} đ</option>{{/each}}</select></label>{{else}}<label>Thời lượng mặc định (giờ)<input type="number" min="0.25" max="168" step="0.25" value={{this.hours}} {{on "input" (fn this.setDefault "hours")}} /></label>{{/if}}<button class="sl-btn" type="button" {{on "click" this.applyDefaults}}>Áp dụng cho các suất đã chọn</button></div>
        <label><input type="checkbox" checked={{this.selectAll}} {{on "change" this.toggleAll}} /> Chọn tất cả</label>
        {{#each this.receiveRows key="id" as |r|}}<article class="sl-competition-entry"><label><input type="checkbox" checked={{r.checked}} {{on "change" (fn this.selectReceive r.id)}} /> STT {{r.entry_number}} · Ô {{r.seat}} · {{r.name}}</label><div class="sl-competition-form"><label>Người trực tiếp câu (tùy chọn)<input value={{r.actual}} maxlength="120" placeholder={{r.name}} {{on "input" (fn this.setConfig r.id "name")}} /></label>{{#if @data.manager_managed}}<label>Gói ca<select {{on "change" (fn this.setConfig r.id "planId")}}><option value="">Chọn gói ca</option>{{#each r.plans as |p|}}<option value={{p.id}} selected={{p.selected}}>{{p.name}} · {{p.minutes}} phút</option>{{/each}}</select></label>{{else}}<label>Thời lượng (giờ)<input type="number" min="0.25" max="168" step="0.25" value={{r.hours}} {{on "input" (fn this.setConfig r.id "hours")}} /></label>{{/if}}<label>Giờ vào<input type="datetime-local" value={{r.start}} {{on "input" (fn this.setConfig r.id "start")}} /></label><label>Giờ ra dự kiến<strong>{{r.end}}</strong></label></div></article>{{else}}<p>Chưa có suất đã xếp ô sẵn sàng nhận.</p>{{/each}}
        <button class="sl-btn sl-primary" type="button" disabled={{if this.receiveValid false true}} {{on "click" this.receiveBatch}}>Nhận {{this.selectedReceive.length}} ô đã chọn</button><p class="sl-muted">Xử lý từng nhóm tối đa 25 suất, không tự thu tiền. Nếu một nhóm lỗi, dừng và thông báo số ô đã nhận.</p>{{/if}}</section>{{/if}}
      {{#unless this.lockTab}}{{#unless this.receiveTab}}<section class="sl-competition-subpanel"><div class="sl-competition-form"><label>Tìm STT, tên, SĐT hoặc ô<input type="search" value={{this.query}} {{on "input" this.setQuery}} /></label><label>Trạng thái<select {{on "change" this.setFilter}}><option value="all">Tất cả</option><option value="unassigned">Chưa xếp</option><option value="assigned">Đã xếp</option><option value="ready">Chờ nhận</option><option value="received">Đã nhận</option></select></label></div>
        <div class="sl-table-wrap"><table class="sl-table sl-competition-table"><thead><tr><th>STT</th><th>Cần thủ</th><th>Ô / trạng thái</th><th>Thao tác</th></tr></thead><tbody>{{#each this.visible key="id" as |r|}}<tr draggable={{this.orderEditable}} {{on "dragstart" (fn this.dragStart r.id)}} {{on "dragover" this.dragOver}} {{on "drop" (fn this.drop r.id)}} {{on "dragend" this.dragEnd}}><td><strong>{{r.entry_number}}</strong></td><td><strong>{{r.name}}</strong>{{#if r.actual_angler}}<small>Người câu: {{r.actual_angler}}</small>{{/if}}{{#if r.phone}}<small>{{r.phone}}</small>{{/if}}</td><td>{{#if r.seat}}Ô {{r.seat}} · {{/if}}{{r.statusLabel}}</td><td>{{#if this.listTab}}<button type="button" class="sl-btn" disabled={{r.disableUp}} {{on "click" (fn this.shift r.id -1)}}>↑</button><button type="button" class="sl-btn" disabled={{r.disableDown}} {{on "click" (fn this.shift r.id 1)}}>↓</button><button type="button" class="sl-btn" {{on "click" (fn this.toggle r.id)}}>Chi tiết</button>{{else}}<button type="button" class="sl-btn" {{on "click" (fn this.selectDraw r)}}>Chọn STT</button>{{#if r.unreceived}}{{#if r.seat}}<button type="button" class="sl-btn" {{on "click" (fn this.unassign r.id)}}>Gỡ ô</button>{{/if}}{{/if}}{{/if}}</td></tr>
        {{#if r.open}}{{#if r.unreceived}}<tr><td colspan="4"><form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.edit r.id)}}><label>Tên đăng ký<input name="name" value={{r.registrant}} maxlength="120" required /></label><label>SĐT<input name="phone" value={{r.phone}} maxlength="40" /></label><button type="submit" class="sl-btn">Lưu tên</button></form>{{#if this.orderEditable}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.moveTo r.id)}}><label>Chuyển đến STT<input name="position" type="number" min="1" max={{this.rows.length}} value={{r.entry_number}} required /></label><button type="submit" class="sl-btn">Chuyển STT</button></form>{{/if}}{{#if r.seat}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.swap r.id)}}><label>Đổi ô với STT<input name="other_number" type="number" min="1" required /></label><label>Lý do<input name="reason" minlength="3" maxlength="200" required /></label><button type="submit" class="sl-btn">Đổi ô</button></form>{{/if}}<button type="button" class="sl-btn sl-danger-action" {{on "click" (fn this.remove r.id)}}>Xóa suất</button>
        <details><summary>Thông tin tiền cọc / đăng ký cũ</summary><form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.payment r.id)}}><label>Số ca<input name="sessions" type="number" min="1" max="20" value={{r.sessions}} required /></label><label>Cọc (đ)<input name="deposit" type="number" min="0" max="100000000" value={{r.deposit}} required /></label><label>Phí dự kiến<input name="fee_due" type="number" min="0" max="100000000" value={{r.fee_due}} /></label><label>Đã thu ghi chú<input name="recorded_paid" type="number" min="0" max="100000000" value={{r.recorded_paid}} /></label><label>Trạng thái<select name="payment_status" value={{r.payment_status}}><option value="unpaid">Chưa thu</option><option value="deposit">Đã cọc</option><option value="paid">Đã thu đủ</option></select></label><button type="submit" class="sl-btn">Lưu thông tin</button></form></details></td></tr>{{/if}}{{/if}}{{else}}<tr><td colspan="4">Không có suất phù hợp.</td></tr>{{/each}}</tbody></table></div>{{#if this.more}}<button type="button" class="sl-btn" {{on "click" this.showMore}}>Xem thêm 25 suất</button>{{/if}}</section>{{/unless}}{{/unless}}
    </section>
  </template>
}
