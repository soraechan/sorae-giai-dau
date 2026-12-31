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
export default class CompetitionEntries extends Component {
  @tracked busy=false;
  @tracked error="";
  @tracked filter="all";
  @tracked query="";
  @tracked limit=10;
  @tracked selected=null;
  @tracked lockText=null;
  @tracked importText="";
  @tracked drawNumber="";
  @tracked managerState=null;
  @tracked planId="";
  get lockMap(){const parsed=parseLockText(this.locked, this.args.data.capacity)||[];const protectedSeats=this.args.data.protected_seats||[];return Array.from({length:this.args.data.capacity},(_,i)=>({n:i+1, locked:parsed.includes(i+1),disabled:protectedSeats.includes(i+1)||this.busy}));}
  get groups(){const map=new Map();for(const r of this.rows){if(!r.group_key)continue;const g=map.get(r.group_key)||{key:r.group_key,name:r.group_name,rows:[]};g.rows.push(r);map.set(g.key,g);}return [...map.values()].map(g=>({...g,count:g.rows.length,arrived:g.rows.filter(r=>r.attendance==="arrived").length,range:g.rows.map(r=>r.entry_number).join(", ")}));}
  get remainingSlots(){return Math.max(0,(this.args.data.competition_capacity??this.args.data.capacity)-this.rows.length);}
  get ready(){return this.rows.filter(r=>r.attendance==="arrived"&&r.seat&&!r.received_at);}
  get batch(){return this.ready.slice(0,25);}
  get managerPath(){const pond=this.args.pondId||this.args.data.manager_pond_id;return pond?"/quan-ly-ho-cau/ponds/"+encodeURIComponent(pond):null;}
  get canManagerBatch(){return Boolean(this.managerPath&&this.args.data.manager_batch_supported);}
  get plans(){return (this.managerState?.plans||[]).filter(p=>p.active);}
  get nextDraw(){return this.rows.find(r=>r.attendance==="arrived"&&!r.seat&&!r.received_at)?.entry_number||"";}
  get drawValue(){return this.drawNumber||this.nextDraw;}
  @action toggleLock(n){const parsed=parseLockText(this.locked,this.args.data.capacity);if(!parsed){this.error="Sửa khoảng ô không hợp lệ trước.";return;}this.lockText=(parsed.includes(n)?parsed.filter(x=>x!==n):[...parsed,n].sort((a,b)=>a-b)).join(", ");}
  @action setDraw(e){this.drawNumber=e.target.value;}
  @action async add(e){e.preventDefault();const form=e.currentTarget;if(await this.post("entries",{operation:"add",...Object.fromEntries(new FormData(form))}))form.reset();}
  @action groupArrival(g){if(window.confirm("Xác nhận tất cả thành viên nhóm đã có mặt?"))return this.post("entries",{operation:"attendance_group",group_key:g});}
  @action closeAttendance(){if(window.confirm("Chốt kiểm phiếu hiện tại? Vẫn có thể bổ sung người đến muộn."))return this.post("entries",{operation:"close_attendance"});}
  @action publicList(){const enable=!this.args.data.public_entry_list;if(!enable||window.confirm("Công khai STT, tên và ô khi cài đặt riêng tư cho phép?"))return this.post("entries",{operation:"public_list",enabled:String(enable)});}
  @action async quickAttendance(e){e.preventDefault();const form=e.currentTarget;if(await this.post("entries",{operation:"attendance",attendance:"arrived",...Object.fromEntries(new FormData(form))}))form.reset();}
  @action async quickAssign(e){e.preventDefault();const form=e.currentTarget;if(await this.post("entries",{operation:"assign",...Object.fromEntries(new FormData(form))})){this.drawNumber="";form.elements.seat.value="";form.elements.seat.focus();}}
  @action edit(id,e){e.preventDefault();return this.post("entries",{operation:"edit",entry_id:id,...Object.fromEntries(new FormData(e.currentTarget))});}
  @action remove(id){const reason=window.prompt("Lý do xóa suất (ít nhất 3 ký tự). STT sẽ không dùng lại.");if(reason?.trim().length>=3)return this.post("entries",{operation:"delete",entry_id:id,reason});}
  @action swap(id,e){e.preventDefault();return this.post("entries",{operation:"swap",entry_id:id,...Object.fromEntries(new FormData(e.currentTarget))});}
  @action async loadPlans(){if(!this.managerPath||this.busy)return;this.busy=true;try{this.managerState=await ajax(this.managerPath+".json");}catch(e){this.error="Không tải được gói ca Manager.";}finally{this.busy=false;}}
  @action setPlan(e){this.planId=e.target.value;}
  @action async receiveBatch(e){e.preventDefault();const batch=this.batch;if(!batch.length||!window.confirm("Nhận "+batch.length+" suất đã kiểm phiếu và xếp ô? Không tự thu tiền."))return;
    if(!this.args.data.manager_managed){return this.post("entries",{operation:"receive_batch",entry_numbers:batch.map(r=>r.entry_number).join(","),ends_at:new FormData(e.currentTarget).get("ends_at")});}
    if(!this.managerState||!this.planId||this.busy)return;this.busy=true;this.error="";
    try{this.managerState=await ajax(this.managerPath+"/command.json",{type:"POST",data:{operation:"receive_competition_batch",revision:this.managerState.profile.revision,request_key:crypto.randomUUID(),payload:JSON.stringify({tournament_id:this.args.data.id,plan_id:Number(this.planId),entry_ids:batch.map(r=>r.id)})}});await this.args.onRefresh();}
    catch(e){this.error=e?.jqXHR?.responseJSON?.errors?.join(". ")||"Không nhận được. Tải lại trước khi thử lại.";this.managerState=null;await this.args.onRefresh();}
    finally{this.busy=false;}
  }
  get rows(){return this.args.data.competition_entries||[];}
  get preStart(){return this.args.data.status==="open";}
  get editable(){return this.preStart||this.args.data.status==="running";}
  get locked(){return this.lockText??(this.args.data.excluded_seats||[]).join(", ");}
  get summary(){return {arrived:this.rows.filter(r=>r.attendance==="arrived").length, waiting:this.rows.filter(r=>r.attendance==="waiting").length, absent:this.rows.filter(r=>r.attendance==="absent").length, assigned:this.rows.filter(r=>r.seat).length, received:this.rows.filter(r=>r.received_at).length};}
  get filtered(){const q=this.query.trim().toLowerCase();const stt=q.match(/^stt\s*(\d+)$/);const seat=q.match(/^ô\s*(\d+)$/);return this.rows.filter(r=>(this.filter==="all"||this.filter==="assigned"&&r.seat||this.filter==="received"&&r.received_at||this.filter===r.attendance)&&(stt?Number(r.entry_number)===Number(stt[1]):seat?Number(r.seat)===Number(seat[1]):[r.entry_number,r.group_name,r.name,r.phone,r.seat].some(v=>String(v??"").toLowerCase().includes(q))));}
  get visible(){return this.filtered.slice(0,this.limit).map(r=>({...r,open:this.selected===r.id,lateArrival:Boolean(this.args.data.attendance_closed_at&&r.checked_in_at&&Date.parse(r.checked_in_at)>Date.parse(this.args.data.attendance_closed_at)),attendanceLabel:({waiting:"Chưa đến",arrived:"Đã đến",absent:"Vắng mặt"})[r.attendance],paymentLabel:({unpaid:"Chưa ghi thu",deposit:"Đã ghi cọc",paid:"Đã ghi đủ"})[r.payment_status],depositLabel:Number(r.deposit).toLocaleString("vi-VN")+" đ",unreceived:!r.received_at&&this.editable,canAssign:r.attendance==="arrived"&&!r.received_at&&this.editable,managerPath:this.args.pondId&&r.seat?"/quan-ly-ho-cau?"+new URLSearchParams({pond_id:this.args.pondId,seat:r.seat,program_id:this.args.data.id}):null}));}
  get more(){return this.filtered.length>this.limit;}
  @action setFilter(e){this.filter=e.target.value;this.limit=10;}
  @action setQuery(e){this.query=e.target.value;this.limit=10;}
  @action setLock(e){this.lockText=e.target.value;}
  @action setImport(e){this.importText=e.target.value;}
  @action showMore(){this.limit+=10;}
  @action toggle(id){this.selected=this.selected===id?null:id;}
  async post(endpoint,data){
    if(this.busy)return false;
    this.busy=true;this.error="";
    try{await ajax("/giai-dau/"+this.args.data.id+"/"+endpoint+".json",{type:"POST",data});await this.args.onRefresh();return true;}
    catch(e){this.error=e?.jqXHR?.responseJSON?.errors?.join(". ")||e?.responseJSON?.errors?.join(". ")||e.message||"Không lưu được";return false;}
    finally{this.busy=false;}
  }
  @action async saveLocks(e){e.preventDefault();const seats=parseLockText(this.locked,this.args.data.capacity);if(!seats){this.error="Khoảng ô không hợp lệ.";return;}if(await this.post("competition-setup",{excluded_seats:this.locked}))this.lockText=null;}
  @action async importRows(e){e.preventDefault();if(!this.importText.trim()||!window.confirm("Nhập thêm các suất trong danh sách? Tên giống nhau vẫn là các suất riêng."))return;if(await this.post("entries",{operation:"import",entries_text:this.importText}))this.importText="";}
  @action attendance(id,status){return this.post("entries",{operation:"attendance",entry_id:id,attendance:status});}
  @action unassign(id){return this.post("entries",{operation:"unassign",entry_id:id});}
  @action assign(id,e){e.preventDefault();return this.post("entries",{operation:"assign",entry_id:id,seat:new FormData(e.currentTarget).get("seat")});}
  @action payment(id,e){e.preventDefault();return this.post("entries",{...Object.fromEntries(new FormData(e.currentTarget)),operation:"payment",entry_id:id});}
  @action choose(n){this.args.onSeat(n);}
  @action openSection(id){const section=document.getElementById(id);if(section){section.open=true;section.scrollIntoView({block:"start",behavior:"smooth"});}}
  <template>
    <section class="sl-panel sl-competition-setup sl-competition-hub" id="sorae-competition-section">
      <h2>📋 Quản lý giải đấu</h2>
      <div class="sl-competition-shortcuts">
        {{#if this.preStart}}<button class="sl-btn" type="button" {{on "click" (fn this.openSection "sorae-competition-lock")}}>🔒 Khóa ô câu</button>{{/if}}
        {{#if this.editable}}<button class="sl-btn" type="button" {{on "click" (fn this.openSection "sorae-competition-registration")}}>📋 Danh sách đăng ký</button>
        <button class="sl-btn" type="button" {{on "click" (fn this.openSection "sorae-competition-attendance")}}>✓ Kiểm phiếu</button>
        <button class="sl-btn" type="button" {{on "click" (fn this.openSection "sorae-competition-draw")}}>▦ Xếp ô bốc thăm</button>
        <button class="sl-btn" type="button" {{on "click" (fn this.openSection "sorae-competition-receive")}}>↪ Nhận ô hàng loạt</button>
        {{#if @data.can_manage_privacy}}<button class="sl-btn" type="button" {{on "click" (fn this.openSection "sorae-competition-public")}}>👁 Công khai danh sách</button>{{/if}}{{/if}}
        <button class="sl-btn" type="button" {{on "click" (fn this.openSection "sorae-competition-list")}}>🔎 Tra cứu suất / STT</button>
      </div>
      <p class="sl-muted">{{this.rows.length}} / {{@data.competition_capacity}} suất · Còn {{this.remainingSlots}} suất</p>
      {{#if this.error}}<p role="alert" class="sl-competition-error">{{this.error}}</p>{{/if}}
      <div class="sl-competition-stats">
        <div><small>Đã đến</small><strong>{{this.summary.arrived}}</strong></div><div><small>Chưa đến</small><strong>{{this.summary.waiting}}</strong></div><div><small>Vắng mặt</small><strong>{{this.summary.absent}}</strong></div><div><small>Đã bốc ô</small><strong>{{this.summary.assigned}}</strong></div><div><small>Đã nhận ô</small><strong>{{this.summary.received}}</strong></div>
      </div>
      {{#if this.preStart}}
        <details class="sl-competition-subpanel" id="sorae-competition-lock"><summary>🔒 Khóa ô câu</summary><form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.saveLocks}}>
          <div class="sl-lock-map">{{#each this.lockMap key="n" as |s|}}<button type="button" data-locked={{s.locked}} disabled={{s.disabled}} aria-pressed={{s.locked}} {{on "click" (fn this.toggleLock s.n)}}>{{s.n}}</button>{{/each}}</div><small>Chạm ô để khóa/mở; ô có dữ liệu không thể khóa. Bấm lưu để áp dụng.</small>
          <label>🔒 Ô không tham gia ({{@data.competition_capacity}} ô thi đấu)<input value={{this.locked}} {{on "input" this.setLock}} placeholder="Ví dụ: 1, 5-10, 30" /></label><button type="submit" class="sl-btn" disabled={{this.busy}}>Lưu ô khóa</button>
        </form></details>
      {{/if}}
      {{#if this.editable}}
        <details class="sl-competition-subpanel" id="sorae-competition-registration"><summary>📋 Danh sách đăng ký</summary><form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.add}}><label>Người đăng ký<input name="name" required maxlength="100" placeholder="Anh A" /></label><label>SĐT<input name="phone" maxlength="40" /></label><label>Số người / ô<input name="quantity" type="number" min="1" max={{@data.capacity}} value="1" required /></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Thêm đăng ký</button></form>
        <form data-sorae-draft="normal" class="sl-competition-form sl-competition-import" {{on "submit" this.importRows}}>
          <label>Nhập nhiều suất đăng ký<textarea rows="5" value={{this.importText}} {{on "input" this.setImport}} placeholder="Tên | SĐT | số ca | tiền cọc (đ) | trạng thái | số người"></textarea></label>
          <small>Mỗi dòng mặc định một suất. Cột cuối là số người (khác số ca). Ví dụ Anh A || 1 | 0 | unpaid | 3. STT tự cấp, không dùng lại khi xóa. Trạng thái: unpaid / deposit / paid. Dữ liệu tiền ở đây để kiểm phiếu, không tự tạo khoản thu trong Manager.</small>
          <button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>Nhập danh sách</button>
        </form></details>
      {{/if}}
      {{#if this.editable}}
        {{#if @data.can_manage_privacy}}<details class="sl-competition-subpanel" id="sorae-competition-public"><summary>👁 Công khai danh sách</summary><p>{{if @data.public_entry_list "Đang công khai theo quyền riêng tư" "Chưa công khai"}}</p><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.publicList}}>{{if @data.public_entry_list "Tắt công khai danh sách" "Công khai danh sách"}}</button></details>{{/if}}
        <details class="sl-competition-subpanel" id="sorae-competition-attendance"><summary>✓ Kiểm phiếu có mặt</summary><div class="sl-competition-actions"><button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.closeAttendance}}>{{if @data.attendance_closed_at "Chốt lại kiểm phiếu" "Chốt kiểm phiếu"}}</button></div>
        {{#if @data.attendance_closed_at}}<small>Đã chốt kiểm phiếu; vẫn có thể bổ sung người đến muộn.</small>{{/if}}
        <form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.quickAttendance}}><label>Kiểm phiếu theo STT<input name="entry_number" type="number" min="1" required /></label><button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>✓ Có mặt</button></form>

        {{#each this.groups key="key" as |g|}}<div class="sl-entry-group"><strong>{{g.name}} · {{g.arrived}}/{{g.count}} có mặt</strong><small>STT {{g.range}}</small><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.groupArrival g.key)}}>Cả nhóm có mặt</button></div>{{/each}}
        </details><details class="sl-competition-subpanel" id="sorae-competition-draw"><summary>▦ Xếp ô bốc thăm thủ công</summary>        <form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.quickAssign}}><label>STT cần thủ<input name="entry_number" type="number" min="1" required value={{this.drawValue}} {{on "input" this.setDraw}} /></label><label>Số ô bốc thủ công<input name="seat" type="number" min="1" max={{@data.capacity}} required /></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Lưu &amp; tiếp theo</button></form></details>
        <details class="sl-competition-subpanel" id="sorae-competition-receive"><summary>↪ Nhận ô hàng loạt</summary>{{#if this.batch.length}}<div class="sl-entry-group"><strong>{{this.ready.length}} suất sẵn sàng nhận ô</strong><small>Tối đa 25 suất theo thứ tự STT mỗi lượt; không tự ghi thu tiền.</small>
          {{#if @data.manager_managed}}{{#if this.canManagerBatch}}
            {{#if this.managerState}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.receiveBatch}}><label>Gói ca Manager<select required {{on "change" this.setPlan}}><option value="">Chọn gói ca</option>{{#each this.plans key="id" as |p|}}<option value={{p.id}}>{{p.name}} · {{p.minutes}} phút · {{p.price}} đ</option>{{/each}}</select></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Nhận {{this.batch.length}} ô</button></form>{{else}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.loadPlans}}>Tải gói ca Manager</button>{{/if}}
          {{else}}<small>Cần cập nhật Manager để nhận hàng loạt; vẫn có thể nhận từng ô.</small>{{/if}}
          {{else}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" this.receiveBatch}}><label>Giờ kết thúc ca<input type="datetime-local" name="ends_at" required /></label><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Nhận {{this.batch.length}} ô</button></form>{{/if}}
        </div>{{else}}<p class="sl-muted">Chưa có suất đã kiểm phiếu và xếp ô sẵn sàng nhận.</p>{{/if}}</details>
      {{/if}}
      <details class="sl-competition-subpanel" id="sorae-competition-list"><summary>🔎 Tra cứu danh sách / STT · {{this.rows.length}} suất</summary><div class="sl-competition-form"><label>Tìm suất<input type="search" value={{this.query}} {{on "input" this.setQuery}} placeholder="STT, tên, nhóm, SĐT, số ô" /></label><label>Trạng thái<select {{on "change" this.setFilter}}><option value="all">Tất cả</option><option value="waiting">Chưa đến</option><option value="arrived">Đã đến</option><option value="absent">Vắng</option><option value="assigned">Đã bốc ô</option><option value="received">Đã nhận ô</option></select></label></div>
      {{#each this.visible key="id" as |r|}}
        <article class="sl-competition-entry">
          <div class="sl-competition-entry-head"><div><strong>{{r.name}}</strong><small>STT {{r.entry_number}} · {{r.sessions}} ca{{#if r.group_name}} · Nhóm {{r.group_name}}{{/if}}{{#if r.phone}} · {{r.phone}}{{/if}}</small></div><span class="sl-entry-seat">{{if r.seat "Ô" "Chưa bốc"}} {{r.seat}}</span><button class="sl-btn" type="button" aria-expanded={{r.open}} {{on "click" (fn this.toggle r.id)}}>{{if r.open "Thu gọn" "Chi tiết"}}</button></div>
          <div class="sl-entry-status"><span>{{r.attendanceLabel}}{{#if r.lateArrival}} · Đến sau chốt{{/if}}</span><span>{{r.paymentLabel}} · {{r.depositLabel}} cọc</span>{{#if r.received_at}}<span>✓ Đã nhận ô</span>{{/if}}</div>
          {{#if r.unreceived}}
            <div class="sl-competition-actions"><button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.attendance r.id "arrived")}}>✓ Đã đến</button><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.attendance r.id "absent")}}>Vắng</button>{{#if r.canAssign}}<form data-sorae-draft="normal" class="sl-entry-draw" {{on "submit" (fn this.assign r.id)}}><input type="number" name="seat" min="1" max={{@data.capacity}} value={{r.seat}} required placeholder="Số ô đã bốc" aria-label="Số ô đã bốc" /><button class="sl-btn" type="submit" disabled={{this.busy}}>Lưu ô</button></form>{{/if}}</div>
            {{#if r.seat}}{{#if r.managerPath}}<a class="sl-btn sl-primary" href={{r.managerPath}}>Nhận ô trong Manager</a>{{else}}<button class="sl-btn sl-primary" type="button" {{on "click" (fn this.choose r.seat)}}>Mở ô để nhận</button>{{/if}}{{/if}}
          {{/if}}
          {{#if r.open}}{{#if r.unreceived}}
            <div class="sl-competition-actions"><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.attendance r.id "waiting")}}>Chưa đến</button>{{#if r.seat}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.unassign r.id)}}>Gỡ số ô bốc</button>{{/if}}</div>
            <form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.edit r.id)}}><label>Tên cần thủ<input name="name" value={{r.name}} maxlength="120" required /></label><label>SĐT<input name="phone" value={{r.phone}} maxlength="40" /></label><button class="sl-btn" type="submit" disabled={{this.busy}}>Sửa cần thủ</button></form>
            {{#if r.seat}}<form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.swap r.id)}}><label>Đổi ô với STT<input name="other_number" type="number" min="1" required /></label><label>Lý do<input name="reason" minlength="3" maxlength="200" required /></label><button class="sl-btn" type="submit" disabled={{this.busy}}>Đổi ô</button></form>{{/if}}
            <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.remove r.id)}}>Xóa suất</button>
            <form data-sorae-draft="normal" class="sl-competition-form" {{on "submit" (fn this.payment r.id)}}><label>Số ca<input type="number" name="sessions" min="1" max="20" value={{r.sessions}} required /></label><label>Cọc đã ghi (đ)<input type="number" name="deposit" min="0" max="100000000" value={{r.deposit}} required /></label><label>Phí đăng ký dự kiến (đ)<input type="number" name="fee_due" min="0" max="100000000" value={{r.fee_due}} /></label><label>Đã thu thực tế (đ, ghi chú)<input type="number" name="recorded_paid" min="0" max="100000000" value={{r.recorded_paid}} /></label><label>Trạng thái thanh toán<select name="payment_status" value={{r.payment_status}}><option value="unpaid">Chưa thu</option><option value="deposit">Đã cọc</option><option value="paid">Đã đủ</option></select></label><button type="submit" class="sl-btn" disabled={{this.busy}}>Lưu thông tin</button></form>
          {{/if}}{{/if}}
        </article>
      {{else}}<p class="sl-muted">Chưa có suất phù hợp.</p>{{/each}}
      {{#if this.more}}<button class="sl-btn" type="button" {{on "click" this.showMore}}>Xem thêm 10 suất</button>{{/if}}
    </details></section>
  </template>
}
