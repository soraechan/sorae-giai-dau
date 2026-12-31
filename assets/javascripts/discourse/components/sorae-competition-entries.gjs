import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";

export default class CompetitionEntries extends Component {
  @tracked busy=false;
  @tracked error="";
  @tracked filter="all";
  @tracked query="";
  @tracked limit=10;
  @tracked selected=null;
  @tracked lockText=null;
  @tracked importText="";
  get rows(){return this.args.data.competition_entries||[];}
  get preStart(){return this.args.data.status==="open";}
  get editable(){return this.preStart||this.args.data.status==="running";}
  get locked(){return this.lockText??(this.args.data.excluded_seats||[]).join(", ");}
  get summary(){return {arrived:this.rows.filter(r=>r.attendance==="arrived").length, waiting:this.rows.filter(r=>r.attendance==="waiting").length, absent:this.rows.filter(r=>r.attendance==="absent").length, assigned:this.rows.filter(r=>r.seat).length, received:this.rows.filter(r=>r.received_at).length};}
  get filtered(){const q=this.query.trim().toLowerCase();return this.rows.filter(r=>(this.filter==="all"||this.filter==="assigned"&&r.seat||this.filter==="received"&&r.received_at||this.filter===r.attendance)&&[r.name,r.phone,r.seat].some(v=>String(v??"").toLowerCase().includes(q)));}
  get visible(){return this.filtered.slice(0,this.limit).map(r=>({...r,open:this.selected===r.id,attendanceLabel:({waiting:"Chưa đến",arrived:"Đã đến",absent:"Vắng mặt"})[r.attendance],paymentLabel:({unpaid:"Chưa ghi thu",deposit:"Đã ghi cọc",paid:"Đã ghi đủ"})[r.payment_status],depositLabel:Number(r.deposit).toLocaleString("vi-VN")+" đ",unreceived:!r.received_at&&this.editable,canAssign:r.attendance==="arrived"&&!r.received_at&&this.editable,managerPath:this.args.pondId&&r.seat?"/quan-ly-ho-cau?"+new URLSearchParams({pond_id:this.args.pondId,seat:r.seat,program_id:this.args.data.id}):null}));}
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
  @action async saveLocks(e){e.preventDefault();if(await this.post("competition-setup",{excluded_seats:this.locked}))this.lockText=null;}
  @action async importRows(e){e.preventDefault();if(!this.importText.trim()||!window.confirm("Nhập thêm các suất trong danh sách? Tên giống nhau vẫn là các suất riêng."))return;if(await this.post("entries",{operation:"import",entries_text:this.importText}))this.importText="";}
  @action attendance(id,status){return this.post("entries",{operation:"attendance",entry_id:id,attendance:status});}
  @action unassign(id){return this.post("entries",{operation:"unassign",entry_id:id});}
  @action assign(id,e){e.preventDefault();return this.post("entries",{operation:"assign",entry_id:id,seat:new FormData(e.currentTarget).get("seat")});}
  @action payment(id,e){e.preventDefault();return this.post("entries",{...Object.fromEntries(new FormData(e.currentTarget)),operation:"payment",entry_id:id});}
  @action choose(n){this.args.onSeat(n);}
  <template>
    <details class="sl-competition-setup">
      <summary>📋 Danh sách thi đấu & kiểm phiếu · {{this.rows.length}} suất</summary>
      {{#if this.error}}<p role="alert" class="sl-competition-error">{{this.error}}</p>{{/if}}
      <div class="sl-competition-stats">
        <div><small>Đã đến</small><strong>{{this.summary.arrived}}</strong></div><div><small>Chưa đến</small><strong>{{this.summary.waiting}}</strong></div><div><small>Vắng mặt</small><strong>{{this.summary.absent}}</strong></div><div><small>Đã bốc ô</small><strong>{{this.summary.assigned}}</strong></div><div><small>Đã nhận ô</small><strong>{{this.summary.received}}</strong></div>
      </div>
      {{#if this.preStart}}
        <form class="sl-competition-form" {{on "submit" this.saveLocks}}>
          <label>🔒 Ô không tham gia ({{@data.competition_capacity}} ô thi đấu)<input value={{this.locked}} {{on "input" this.setLock}} placeholder="Ví dụ: 1, 15, 30" /></label><button type="submit" class="sl-btn" disabled={{this.busy}}>Lưu ô khóa</button>
        </form>
        <form class="sl-competition-form sl-competition-import" {{on "submit" this.importRows}}>
          <label>Nhập nhiều suất đăng ký<textarea rows="5" value={{this.importText}} {{on "input" this.setImport}} placeholder="Tên | SĐT | số ca | tiền cọc (đ) | trạng thái"></textarea></label>
          <small>Mỗi dòng một suất. Có thể chỉ nhập tên. Trạng thái: unpaid / deposit / paid. Dữ liệu tiền ở đây để kiểm phiếu, không tự tạo khoản thu trong Manager.</small>
          <button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>Nhập danh sách</button>
        </form>
      {{/if}}
      <div class="sl-competition-form"><label>Tìm suất<input type="search" value={{this.query}} {{on "input" this.setQuery}} placeholder="Tên, số điện thoại, số ô" /></label><label>Trạng thái<select {{on "change" this.setFilter}}><option value="all">Tất cả</option><option value="waiting">Chưa đến</option><option value="arrived">Đã đến</option><option value="absent">Vắng</option><option value="assigned">Đã bốc ô</option><option value="received">Đã nhận ô</option></select></label></div>
      {{#each this.visible key="id" as |r|}}
        <article class="sl-competition-entry">
          <div class="sl-competition-entry-head"><div><strong>{{r.name}}</strong><small>#{{r.id}} · {{r.sessions}} ca{{#if r.phone}} · {{r.phone}}{{/if}}</small></div><span class="sl-entry-seat">{{if r.seat "Ô" "Chưa bốc"}} {{r.seat}}</span><button class="sl-btn" type="button" aria-expanded={{r.open}} {{on "click" (fn this.toggle r.id)}}>{{if r.open "Thu gọn" "Chi tiết"}}</button></div>
          <div class="sl-entry-status"><span>{{r.attendanceLabel}}</span><span>{{r.paymentLabel}} · {{r.depositLabel}} cọc</span>{{#if r.received_at}}<span>✓ Đã nhận ô</span>{{/if}}</div>
          {{#if r.unreceived}}
            <div class="sl-competition-actions"><button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.attendance r.id "arrived")}}>✓ Đã đến</button><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.attendance r.id "absent")}}>Vắng</button>{{#if r.canAssign}}<form class="sl-entry-draw" {{on "submit" (fn this.assign r.id)}}><input type="number" name="seat" min="1" max={{@data.capacity}} value={{r.seat}} required placeholder="Số ô đã bốc" aria-label="Số ô đã bốc" /><button class="sl-btn" type="submit" disabled={{this.busy}}>Lưu ô</button></form>{{/if}}</div>
            {{#if r.seat}}{{#if r.managerPath}}<a class="sl-btn sl-primary" href={{r.managerPath}}>Nhận ô trong Manager</a>{{else}}<button class="sl-btn sl-primary" type="button" {{on "click" (fn this.choose r.seat)}}>Mở ô để nhận</button>{{/if}}{{/if}}
          {{/if}}
          {{#if r.open}}{{#if r.unreceived}}
            <div class="sl-competition-actions"><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.attendance r.id "waiting")}}>Chưa đến</button>{{#if r.seat}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.unassign r.id)}}>Gỡ số ô bốc</button>{{/if}}</div>
            <form class="sl-competition-form" {{on "submit" (fn this.payment r.id)}}><label>Số ca<input type="number" name="sessions" min="1" max="20" value={{r.sessions}} required /></label><label>Cọc đã ghi (đ)<input type="number" name="deposit" min="0" max="100000000" value={{r.deposit}} required /></label><label>Trạng thái thanh toán<select name="payment_status" value={{r.payment_status}}><option value="unpaid">Chưa thu</option><option value="deposit">Đã cọc</option><option value="paid">Đã đủ</option></select></label><button type="submit" class="sl-btn" disabled={{this.busy}}>Lưu thông tin</button></form>
          {{/if}}{{/if}}
        </article>
      {{else}}<p class="sl-muted">Chưa có suất phù hợp.</p>{{/each}}
      {{#if this.more}}<button class="sl-btn" type="button" {{on "click" this.showMore}}>Xem thêm 10 suất</button>{{/if}}
    </details>
  </template>
}
