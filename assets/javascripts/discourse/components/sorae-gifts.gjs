import DateTime from "./sorae-datetime";
import { draftForm, scopeFor, clearDraft } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { compressPhoto } from "../lib/sorae-photo";
import { ajax } from "discourse/lib/ajax";

export default class Gifts extends Component {
  get draftScope() { return scopeFor(this,this.args.data.id); }
  @tracked editing = false;
  @tracked editingGift=null;
  @tracked scheduleOpen=false;
  @tracked panels={};
  @tracked expandedLogs={};
  @tracked stockKeys={};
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
          expense_name:gift.title+" – ô "+g.seat,expense_category:"gift"}).toString():null}));
      const pending=grants.filter(g=>!g.delivered);
      const pendingApproval=Number(gift.pending_approval??pending.filter(g=>!g.approved).length);
      const pendingDelivery=Number(gift.pending_delivery??pending.filter(g=>g.approved).length);
      return {
        ...gift, draftKey:"gift-stock-"+gift.id, addKey:"gift-add-"+gift.id, stockRequestKey:this.stockKeys[gift.id],
        inputStock:this.stockDrafts[gift.id]??gift.stock??"",
        limitedStock: gift.stock !== null && gift.stock !== undefined,
        hasStockBar: Number(gift.stock) > 0,
        pendingApproval,pendingDelivery,pendingTotal:pendingApproval+pendingDelivery,pendingGrants:pending,
        latestGrants:this.expandedLogs[gift.id]?grants:grants.slice(0,3),moreLogs:grants.length>3,allLogs:Boolean(this.expandedLogs[gift.id]),
        showStock:this.panels[gift.id]==="stock",showDelivery:this.panels[gift.id]==="deliver",showPhoto:this.panels[gift.id]==="photo",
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
      await ajax(`/giai-dau/${this.args.data.id}/${path}.json`, { type: "POST", data });
      saved=true;
      if(form) clearDraft(form);
      if(path==="gift-program" && (!data.operation||data.operation==="edit")){this.editing=false;this.editingGift=null;}
      if(path==="gift-program"&&data.operation==="add_stock"){this.stockKeys={...this.stockKeys,[data.gift_id]:this.newStockKey()};form?.reset();}
      await this.args.onRefresh();
      if(path==="recurrence")this.recurrenceDraft=null;
      if(path==="gift-program"&&["stock","add_stock"].includes(data.operation)){const next={...this.stockDrafts};delete next[data.gift_id];this.stockDrafts=next;}
    } catch (e) { this.error = saved?"Đã lưu trên máy chủ nhưng chưa đồng bộ giao diện. Kiểm tra lại số liệu trước khi thao tác.":e.jqXHR?.responseJSON?.errors?.join(" ") || "Chưa rõ kết quả lưu. Kiểm tra hoặc thử lại cùng yêu cầu."; }
    finally { this.busy = false; }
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
  @action deliverAll(id) { if(window.confirm("Xác nhận đã trao tất cả phần quà đã duyệt của chương trình này?")) { return this.send("gift-deliver",{gift_id:id,operation:"deliver_all"}); } }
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
          <h3>{{if this.editingGift "Chỉnh sửa chương trình quà" "Tạo chương trình quà"}}</h3>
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
          <label>Giới hạn phần quà mỗi ô (trống = không giới hạn)<input name="seat_limit" type="number" min="1" max="3000" value={{this.giftForm.seat_limit}} /></label>
          <label><input type="checkbox" name="manual" value="true" checked={{this.createManual}} /> Chủ hồ duyệt quà</label>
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
              <button class="sl-btn" type="button" disabled={{if gift.can_edit this.busy true}} title={{if gift.can_edit "Chỉnh sửa chương trình" "Đã có lượt quà; bảo toàn điều kiện và phần thưởng"}} {{on "click" (fn this.edit gift)}}>✎ Chỉnh sửa</button>
              {{#if gift.can_pause}}<button class="sl-btn sl-gift-stop" type="button" disabled={{this.busy}} {{on "click" (fn this.pauseGift gift.id "pause")}}>Ⅱ Tạm dừng</button>{{/if}}
              {{#if gift.can_resume}}<button class="sl-btn sl-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.pauseGift gift.id "resume")}}>▶ Tiếp tục tặng quà</button>{{/if}}
            </div>
            {{#unless gift.can_edit}}<small class="sl-muted">Đã ghi nhận quà; chỉ chỉnh số lượng hoặc ảnh.</small>{{/unless}}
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
              <div class="sl-gift-editor-panel">
                <div class="sl-section-head"><h4>Quà chờ duyệt / trao</h4>{{#if gift.pendingDelivery}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.deliverAll gift.id)}}>Trao tất cả đã duyệt</button>{{/if}}</div>
                <ul class="sl-gift-owner-list">{{#each gift.pendingGrants key="id" as |g|}}<li><div><strong>Ô {{g.seat}}{{#if g.public_angler}} · {{g.public_angler}}{{/if}} · {{g.fish_count}} cá</strong><small>{{if g.approved "Chờ trao" "Chờ duyệt"}}</small></div>{{#if g.approved}}<button class="sl-btn sl-primary" disabled={{this.busy}} type="button" {{on "click" (fn this.grant gift.id g.id "deliver")}}>Đã trao</button>{{else}}<button class="sl-btn" disabled={{this.busy}} type="button" {{on "click" (fn this.grant gift.id g.id "approve")}}>Duyệt</button>{{/if}}</li>{{else}}<li class="sl-muted">Không có phần quà đang chờ.</li>{{/each}}</ul>
              </div>
            {{/if}}
            <div class="sl-section-head sl-gift-history-head"><h4>Nhật ký quà tặng</h4>{{#if gift.moreLogs}}<button class="sl-text-btn" type="button" {{on "click" (fn this.toggleLogs gift.id)}}>{{if gift.allLogs "Thu gọn" "Xem tất cả"}}</button>{{/if}}</div>
            <ul class="sl-gift-owner-list">{{#each gift.latestGrants key="id" as |g|}}<li><div><strong>Ô {{g.seat}}{{#if g.public_angler}} · {{g.public_angler}}{{/if}} · {{g.fish_count}} cá</strong><small>{{g.time_label}}</small></div><span class="sl-gift-log-state" data-delivered={{g.delivered}}>{{if g.delivered "Đã trao" (if g.approved "Chờ trao" "Chờ duyệt")}}</span>{{#if g.financePath}}<a class="sl-btn" href={{g.financePath}}>Ghi chi</a>{{/if}}</li>{{else}}<li class="sl-muted">Chưa ghi nhận quà.</li>{{/each}}</ul>
          </article>
          {{else}}
          <article class="sl-gift-card">
            <div class="sl-section-head"><h3>{{gift.title}}</h3><span>{{gift.status}}</span></div>
            <p><strong>{{gift.reward}}</strong></p>
            {{#if gift.photo_url}}<a href={{gift.photo_url}} target="_blank" rel="noopener noreferrer"><img class="sl-gift-photo" src={{gift.photo_url}} alt="Ảnh phần quà" loading="lazy" /></a>{{/if}}
            {{#if @data.display.schedule}}<p class="sl-muted">{{gift.starts_label}} – {{gift.ends_label}}</p>{{/if}}
            {{#if @data.display.gift_stock}}
            {{#if gift.limitedStock}}
              <div class="sl-gift-metrics">
                <div><span>Còn lại</span><strong class="sl-gift-remaining">{{gift.remaining}}</strong></div>
                <div><span>Tổng số</span><strong>{{gift.stock}}</strong></div>
                <div><span>Đã trao</span><strong>{{gift.delivered}}</strong></div>
              </div>
              {{#if gift.hasStockBar}}<progress class="sl-gift-progress" aria-label="Số phần quà đã ghi nhận" max={{gift.stock}} value={{gift.allocated}}></progress>{{/if}}
              <p class="sl-muted">Đã ghi nhận {{gift.allocated}} phần</p>
            {{else}}
              <div class="sl-gift-metrics">
                <div><span>Đã ghi nhận</span><strong class="sl-gift-remaining">{{gift.allocated}}</strong></div>
                <div><span>Đã trao</span><strong>{{gift.delivered}}</strong></div>
              </div>
              <p class="sl-muted">Không giới hạn số phần quà</p>
            {{/if}}
            {{/if}}
            {{#if @data.display.gift_history}}<details class="sl-gift-grants"><summary>Nhật ký quà tặng</summary>
            <ul class="sl-gift-list">
              {{#each gift.grants as |g|}}
                <li>Ô {{g.seat}}{{#if g.public_angler}} · {{g.public_angler}}{{/if}} · {{g.fish_count}} cá · {{if g.delivered "Đã trao" (if g.approved "Chờ trao" "Chờ duyệt")}}
                </li>
              {{/each}}
            </ul>
            </details>{{/if}}
          </article>
          {{/if}}
        {{else}}<p class="sl-muted">Chưa có chương trình quà.</p>{{/each}}
      </div>
    </section>
  </template>
}
