import { draftForm, scopeFor, clearDraft } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { ajax } from "discourse/lib/ajax";
export default class SpontaneousGifts extends Component {
  get draftScope(){return scopeFor(this,this.args.data.id);}
  get draftKey(){return "spontaneous-"+(this.draft?.id || this.args.seat?.number || "global");}
  @tracked draft = null;
  @tracked busy = false;
  @tracked error = "";
  get rows() {
    return (this.args.data.spontaneous_gifts || []).filter(g=>!this.args.seat || g.seat === this.args.seat.number).slice().reverse().map(g=>({...g,
      label: g.kind==="pending"?"Giá trị sẽ cập nhật sau":g.kind==="secret"?"Phần thưởng bí mật":g.value || "Không công khai giá trị",
      status: g.cancelled?"Đã hủy":g.delivered?"Đã trao":"Chờ trao",
      editable: this.args.manage && !g.cancelled,
    }));
  }
  get canAdd() { return this.args.manage && this.args.seat && this.args.data.status!=="cancelled"; }
  get cash() { return this.draft?.kind==="cash"; }
  get gift() { return this.draft?.kind==="gift"; }
  get secret() { return this.draft?.kind==="secret"; }
  get pending() { return this.draft?.kind==="pending"; }
  @tracked formKind="pending";
  get formCash(){return this.formKind==="cash";}
  get formPending(){return this.formKind==="pending";}
  get options(){return [["pending","Chưa xác định"],["cash","Tiền mặt"],["gift","Hiện vật"],["service","Ca câu / Dịch vụ"],["secret","Bí mật"]].filter(([key])=>key!=="secret"||this.draft?.kind==="secret").map(([key,label])=>({key,label,active:key===this.formKind}));}
  @action pickKind(kind){if(this.draft?.delivered&&kind==="pending")return;this.formKind=kind;}
  @action quickValue(value,e){const input=e.currentTarget.closest("form")?.elements.namedItem("value");if(input){input.value=value;input.dispatchEvent(new Event("input",{bubbles:true}));}}
  @action restoreGift(e){if(e.detail.form_kind)this.formKind=e.detail.form_kind;}
  get valueRequired() { return ["cash","gift","service"].includes(this.formKind); }
  @action add() { this.draft={title:"Rung đột xuất",kind:"pending",public_value:true,delivered:false};this.formKind="pending";this.error=""; }
  @action edit(g) { this.draft={...g};this.formKind=g.kind;this.error=""; }
  @action close() { this.draft=null;this.error=""; }
  @action keydown(e){if(e.key==="Escape"&&!this.busy){e.preventDefault();e.stopPropagation();this.close();}}
  @action async submit(e) {
    e.preventDefault();
    const d=Object.fromEntries(new FormData(e.currentTarget));
    const data={...d,kind:this.formKind==="service"?"gift":this.formKind,seat:this.args.seat?.number,gift_id:this.draft.id,public_value:this.formPending?(this.draft.public_value?"true":"false"):(d.public_value||"false"),sponsor:this.draft.sponsor,note:this.draft.note,delivered:this.draft.delivered||d.delivered?"true":"false"};
    delete data.form_kind;
    await this.send(data,e.currentTarget);
  }
  @action cancel(g) {
    const reason=window.prompt("Lý do hủy phần quà (3–200 ký tự):");
    if(reason?.trim().length>=3){return this.send({gift_id:g.id,operation:"cancel",reason});}
  }
  async send(data,form) {
    if(this.busy)return;
    this.busy=true;this.error="";
    try{
      await ajax(`/giai-dau/${this.args.data.id}/spontaneous-gift.json`,{type:"POST",data});
      if(form) clearDraft(form); this.draft=null; await this.args.onRefresh();
    }catch(e){this.error=e?.jqXHR?.responseJSON?.errors?.join(" ")||"Không lưu được phần quà.";}
    finally{this.busy=false;}
  }
  <template>
    {{#if this.canAdd}}<button type="button" class="sl-btn sl-gift-action" {{on "click" this.add}}>🎁 Tặng Rung / Quà</button>{{/if}}
    {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
    {{#if this.draft}}
      <div class="sl-modal-backdrop sl-gift-modal"><section class="sl-modal" role="dialog" aria-modal="true" aria-label="Tặng Rung / Quà" {{on "keydown" this.keydown}}>
        <div class="sl-section-head"><h3>{{if this.draft.id "Sửa Rung" "🎁 Tặng Rung / Quà"}} · Ô {{if @seat.number @seat.number this.draft.seat}}</h3><button type="button" class="sl-btn sl-icon-btn" aria-label="Đóng" disabled={{this.busy}} {{on "click" this.close}}>×</button></div>
        {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
        <form class="sl-gift-form sl-gift-compact" {{draftForm this.draftScope this.draftKey true}} {{on "sorae-restore" this.restoreGift}} {{on "submit" this.submit}}>
          <input type="hidden" name="form_kind" value={{this.formKind}} />
          {{#unless this.draft.id}}{{#unless @seat.occupied}}<label>Người nhận (ô chưa nhận chỗ)<input name="recipient" required maxlength="50" /></label>{{/unless}}{{/unless}}
          <label>Tên phần thưởng<input name="title" required maxlength="100" value={{this.draft.title}} /></label>
          <div class="sl-seat-actions">{{#each this.options as |opt|}}<button type="button" data-draft-change="true" class={{if opt.active "sl-btn sl-primary" "sl-btn"}} aria-pressed={{opt.active}} {{on "click" (fn this.pickKind opt.key)}}>{{opt.label}}</button>{{/each}}</div>
          {{#unless this.formPending}}<label>{{if this.formCash "Giá trị tiền mặt (mô tả)" "Nội dung phần thưởng"}}<input name="value" maxlength="200" required={{this.valueRequired}} value={{this.draft.value}} placeholder={{if this.formCash "100.000 đ" "1 con gà / 1 ca câu"}} /></label>
          {{#if this.formCash}}<div class="sl-quick-hours"><button type="button" class="sl-btn" {{on "click" (fn this.quickValue "50.000 đ")}}>50k</button><button type="button" class="sl-btn" {{on "click" (fn this.quickValue "100.000 đ")}}>100k</button><button type="button" class="sl-btn" {{on "click" (fn this.quickValue "200.000 đ")}}>200k</button><button type="button" class="sl-btn" {{on "click" (fn this.quickValue "500.000 đ")}}>500k</button></div>{{/if}}{{/unless}}
          {{#unless this.formPending}}<label><input type="checkbox" name="public_value" value="true" checked={{this.draft.public_value}} /> Công khai giá trị</label><label><input type="checkbox" name="delivered" value="true" checked={{this.draft.delivered}} disabled={{this.draft.delivered}} /> Đã trao cho cần thủ</label>{{/unless}}
          <button class="sl-btn sl-primary sl-submit" type="submit" disabled={{this.busy}}>Xác nhận tặng Rung / Quà</button>
        </form>
      </section></div>
    {{/if}}
    {{#unless @compact}}{{#if this.rows.length}}
      <details class="sl-spontaneous"><summary>Rung đột xuất ({{this.rows.length}})</summary>
        {{#each this.rows key="id" as |g|}}
          <div class="sl-gift-card"><strong>Ô {{g.seat}} · {{g.title}}</strong><p>{{g.label}} · {{g.status}}</p>{{#if g.recipient}}<p>{{g.recipient}}</p>{{/if}}{{#if g.sponsor}}<p>{{g.sponsor}}</p>{{/if}}
            {{#if g.editable}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.edit g)}}>Cập nhật</button>{{#unless g.delivered}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.cancel g)}}>Hủy</button>{{/unless}}{{/if}}
          </div>
        {{/each}}
      </details>
    {{/if}}{{/unless}}
  </template>
}
