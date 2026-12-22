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
  get valueRequired() { return ["cash","gift"].includes(this.draft?.kind); }
  @action add() { this.draft={title:"Rung đột xuất",kind:"pending",public_value:true,delivered:false};this.error=""; }
  @action edit(g) { this.draft={...g};this.error=""; }
  @action close() { this.draft=null;this.error=""; }
  @action kindChange(e) { this.draft={...this.draft,kind:e.target.value,delivered:e.target.value==="pending"?false:this.draft.delivered}; }
  @action async submit(e) {
    e.preventDefault();
    const d=Object.fromEntries(new FormData(e.currentTarget));
    const data={...d,kind:this.draft.kind,seat:this.args.seat?.number,gift_id:this.draft.id,public_value:d.public_value||"false",delivered:d.delivered||"false"};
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
      <form class="sl-gift-form" {{draftForm this.draftScope this.draftKey true}} {{on "submit" this.submit}}>
        <h3>{{if this.draft.id "Sửa Rung" "Tặng Rung đột xuất"}}</h3>
        {{#unless this.draft.id}}{{#unless @seat.occupied}}<label>Người nhận<input name="recipient" required maxlength="50" /></label>{{/unless}}{{/unless}}
        <label>Tên phần thưởng<input name="title" required maxlength="100" value={{this.draft.title}} /></label>
        <label>Hình thức<select name="kind" {{on "change" this.kindChange}} value={{this.draft.kind}}>
          <option value="pending" selected={{this.pending}}>Chưa xác định giá trị</option><option value="cash" selected={{this.cash}}>Tiền mặt (mô tả)</option><option value="gift" selected={{this.gift}}>Hiện vật / dịch vụ</option><option value="secret" selected={{this.secret}}>Bí mật</option>
        </select></label>
        {{#unless this.pending}}<label>Giá trị / mô tả<input name="value" maxlength="200" required={{this.valueRequired}} value={{this.draft.value}} /></label>{{/unless}}
        <label>Người tài trợ<input name="sponsor" maxlength="100" value={{this.draft.sponsor}} /></label>
        <label>Ghi chú nội bộ<input name="note" maxlength="250" value={{this.draft.note}} /></label>
        <label><input type="checkbox" name="public_value" value="true" checked={{this.draft.public_value}} /> Công khai giá trị</label>
        <label><input type="checkbox" name="delivered" value="true" checked={{this.draft.delivered}} disabled={{this.pending}} /> Đã trao</label>
        <div class="sl-header-actions"><button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Lưu Rung</button><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.close}}>Đóng</button></div>
      </form>
    {{/if}}
    {{#if this.rows.length}}
      <details class="sl-spontaneous"><summary>Rung đột xuất ({{this.rows.length}})</summary>
        {{#each this.rows key="id" as |g|}}
          <div class="sl-gift-card"><strong>Ô {{g.seat}} · {{g.title}}</strong><p>{{g.label}} · {{g.status}}</p>{{#if g.recipient}}<p>{{g.recipient}}</p>{{/if}}{{#if g.sponsor}}<p>{{g.sponsor}}</p>{{/if}}
            {{#if g.editable}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.edit g)}}>Cập nhật</button>{{#unless g.delivered}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" (fn this.cancel g)}}>Hủy</button>{{/unless}}{{/if}}
          </div>
        {{/each}}
      </details>
    {{/if}}
  </template>
}
