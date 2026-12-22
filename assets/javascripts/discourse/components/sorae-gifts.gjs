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
  @tracked busy = false;
  @tracked error = "";
  @tracked dates={start:"",end:""};
  @tracked recurrenceDraft=null;
  @tracked stockDrafts={};
  @action setDate(name,e){this.dates={...this.dates,[name]:e.target.value};}
  @action setRecurrence(name,e){this.recurrenceDraft={days:this.days,auto:this.auto,...this.recurrenceDraft,[name]:e.target.type==="checkbox"?e.target.checked:e.target.value};}
  @action setStock(id,e){this.stockDrafts={...this.stockDrafts,[id]:e.target.value};}
  get gifts() {
    return (this.args.data?.gifts || []).map((gift) => ({
      ...gift, draftKey: "gift-stock-"+gift.id, inputStock:this.stockDrafts[gift.id]??gift.stock??"",
      limitedStock: gift.stock !== null && gift.stock !== undefined,
      hasStockBar: Number(gift.stock) > 0,
    }));
  }

  get days() { return this.recurrenceDraft?.days ?? (this.args.data.recurrence_days || []).join(","); }
  get auto() { return this.recurrenceDraft?.auto ?? Boolean(this.args.data.recurrence_auto); }
  @action saveDays(event) { event.preventDefault(); return this.send("recurrence", {days: new FormData(event.currentTarget).get("days"), auto: new FormData(event.currentTarget).get("auto") || "false"},event.currentTarget); }
  @action async nextOccurrence() {
    if (this.busy || !window.confirm("Tạo chương trình lần kế tiếp theo lịch đã lưu?")) { return; }
    this.busy = true; this.error = "";
    try { const result = await ajax(`/giai-dau/${this.args.data.id}/copy.json`, {type:"POST", data:{next_occurrence:"true"}}); window.location.assign(result.public_path); }
    catch(e) { this.error = e.jqXHR?.responseJSON?.errors?.join(" ") || "Không tạo được chương trình."; }
    finally { this.busy = false; }
  }
  @action toggle() { if(!this.editing)this.dates={start:this.args.data.starts_at||"",end:this.args.data.ends_at||""};this.editing = !this.editing; }
  async send(path, data, form) {
    if (this.busy) { return; }
    this.busy = true; this.error = "";
    try {
      await ajax(`/giai-dau/${this.args.data.id}/${path}.json`, { type: "POST", data });
      if(form) clearDraft(form);
      if(path==="gift-program" && !data.operation) this.editing=false;
      await this.args.onRefresh();
      if(path==="recurrence")this.recurrenceDraft=null;
      if(path==="gift-program"&&data.operation==="stock"){const next={...this.stockDrafts};delete next[data.gift_id];this.stockDrafts=next;}
    } catch (e) { this.error = e.jqXHR?.responseJSON?.errors?.join(" ") || "Không lưu được. Hãy thử lại."; }
    finally { this.busy = false; }
  }
  @action save(event) {
    event.preventDefault();
    const data = Object.fromEntries(new FormData(event.currentTarget));
    data.stackable ||= "false";
    return this.send("gift-program", data,event.currentTarget);
  }
  @action stock(id, event) {
    event.preventDefault();
    return this.send("gift-program", { gift_id: id, operation: "stock", stock: new FormData(event.currentTarget).get("stock") },event.currentTarget);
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
        {{#if @manage}}<button type="button" class="sl-btn sl-primary" {{on "click" this.toggle}}>{{if this.editing "Đóng biểu mẫu" "+ Tạo chương trình quà"}}</button>{{/if}}
      </div>
      {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
      {{#if @manage}}
        <details class="sl-gift-admin"><summary>Lịch lặp chương trình</summary>
          <form class="sl-inline-form" {{draftForm this.draftScope "recurrence"}} {{on "submit" this.saveDays}}>
            <label>Ngày lặp (0 = Chủ nhật, 1 = Thứ hai … 6 = Thứ bảy)<input name="days" value={{this.days}} {{on "input" (fn this.setRecurrence "days")}} placeholder="6 hoặc 0,6" /></label>
            <label><input type="checkbox" name="auto" value="true" checked={{this.auto}} {{on "change" (fn this.setRecurrence "auto")}} /> Tự tạo phiên trong ngày lặp</label>
            <button class="sl-btn" type="submit" disabled={{this.busy}}>Lưu lịch</button>
            <button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.nextOccurrence}}>Tạo lần kế tiếp</button>
          </form>
        </details>
      {{/if}}
      {{#if this.editing}}
        <form class="sl-gift-form" {{draftForm this.draftScope "gift-create" true}} {{on "submit" this.save}}>
          <label>Tên chương trình<input name="title" required maxlength="100" placeholder="Rung sáng / Lên cá tặng gà" /></label>
          <label>Quà tặng (mô tả)<input name="reward" required maxlength="200" placeholder="1 con gà" /></label>
          <label>Bắt đầu (giờ Việt Nam)<input type="datetime-local" name="starts_at" required value={{this.dates.start}} {{on "input" (fn this.setDate "start")}} /></label>
          <label>Kết thúc (giờ Việt Nam)<input type="datetime-local" name="ends_at" required value={{this.dates.end}} {{on "input" (fn this.setDate "end")}} /></label>
          <label>Số phần quà (trống = không giới hạn)<input name="stock" type="number" min="0" max="10000" /></label>
          <label>Loại cá (trống = mọi loại)<input name="species" maxlength="80" /></label>
          <label>Trọng lượng tối thiểu (kg, 0 = không cần cân)<input name="min_weight_kg" type="number" min="0" max="1000" step="0.001" value="0" /></label>
          <label>Số cá đổi một phần quà<input name="fish_per_gift" type="number" min="1" max="3000" value="1" required /></label>
          <label>Giới hạn phần quà mỗi ô (trống = không giới hạn)<input name="seat_limit" type="number" min="1" max="3000" /></label>
          <label><input type="checkbox" name="manual" value="true" /> Chủ hồ duyệt quà</label>
          <label><input type="checkbox" name="stackable" value="true" checked /> Cho phép cùng cá nhận quà từ chương trình khác</label>
          <button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>Lưu chương trình</button>
        </form>
      {{/if}}
      <div class="sl-gift-grid">
        {{#each this.gifts key="id" as |gift|}}
          <article class="sl-gift-card">
            <div class="sl-section-head"><h3>{{gift.title}}</h3><span>{{gift.status}}</span></div>
            <p><strong>{{gift.reward}}</strong></p>
            {{#if gift.photo_url}}<a href={{gift.photo_url}} target="_blank" rel="noopener noreferrer"><img class="sl-gift-photo" src={{gift.photo_url}} alt="Ảnh phần quà" loading="lazy" /></a>{{/if}}
            {{#if @manage}}<details class="sl-gift-admin"><summary>Ảnh quà tặng</summary><label>Ảnh quà (tùy chọn)<input type="file" accept="image/*" disabled={{this.busy}} {{on "change" (fn this.photo gift.id)}} /></label>
              {{#if gift.photo_url}}<button class="sl-btn" type="button" {{on "click" (fn this.removePhoto gift.id)}} disabled={{this.busy}}>Gỡ ảnh</button>{{/if}}
            </details>{{/if}}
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
            {{#if @manage}}
              <details class="sl-gift-admin"><summary>Quản lý số lượng và trao quà</summary>
              <form class="sl-inline-form" {{draftForm this.draftScope gift.draftKey}} {{on "submit" (fn this.stock gift.id)}}>
                <label>Tổng số quà<input name="stock" type="number" min={{gift.delivered}} max="10000" value={{gift.inputStock}} {{on "input" (fn this.setStock gift.id)}} /></label>
                <button class="sl-btn" type="submit" disabled={{this.busy}}>Cập nhật</button>
              </form>
              {{#unless gift.stopped}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.stop gift.id)}}>Dừng chương trình</button>{{/unless}}
              <button class="sl-btn" type="button" {{on "click" (fn this.deliverAll gift.id)}} disabled={{this.busy}}>Đã trao tất cả quà đã duyệt</button>
              </details>
            {{/if}}
            {{#if @data.display.gift_history}}<details class="sl-gift-grants"><summary>Nhật ký quà tặng</summary>
            <ul class="sl-gift-list">
              {{#each gift.grants as |g|}}
                <li>Ô {{g.seat}} · {{g.fish_count}} cá · {{if g.delivered "Đã trao" (if g.approved "Chờ trao" "Chờ duyệt")}}
                  {{#if @manage}}{{#unless g.delivered}}
                    {{#if g.approved}}<button class="sl-btn" disabled={{this.busy}} type="button" {{on "click" (fn this.grant gift.id g.id "deliver")}}>Đã trao</button>
                    {{else}}<button class="sl-btn" disabled={{this.busy}} type="button" {{on "click" (fn this.grant gift.id g.id "approve")}}>Duyệt</button>{{/if}}
                  {{/unless}}{{/if}}
                </li>
              {{/each}}
            </ul>
            </details>{{/if}}
          </article>
        {{else}}<p class="sl-muted">Chưa có chương trình quà.</p>{{/each}}
      </div>
    </section>
  </template>
}
