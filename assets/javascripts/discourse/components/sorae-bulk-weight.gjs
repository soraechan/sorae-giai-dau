import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";

const kg = (grams) => (grams / 1000).toLocaleString("vi-VN", { maximumFractionDigits: 3 }) + " kg";
const key = () => globalThis.crypto?.randomUUID?.() || ("bulk-"+Date.now()+"-"+Math.random().toString(36).slice(2));

export default class BulkWeight extends Component {
  @tracked open = false;
  @tracked busy = false;
  @tracked error = "";
  @tracked loadedSeat = null;
  @tracked fish = [];
  @tracked groups = [];
  @tracked selected = [];
  @tracked weight = "";
  requestKey = null;

  get visible(){ return this.open && this.loadedSeat === this.args.seat.number; }
  get rows(){ return this.fish.map(r=>({...r, selected:this.selected.includes(r.id), label:r.weight_grams==null?"Chưa cân riêng":kg(r.weight_grams), canIndividual:r.weight_grams==null})); }
  get selectedRows(){return this.fish.filter(r=>this.selected.includes(r.id));}
  get knownGrams(){return this.selectedRows.reduce((sum,r)=>sum+(r.weight_grams||0),0);}
  get missing(){return this.selectedRows.filter(r=>r.weight_grams==null).length;}
  get enteredGrams(){const value=Number(String(this.weight).replace(",","."));return Number.isFinite(value)?Math.round(value*1000):0;}
  get knownLabel(){return kg(this.knownGrams);}
  get residualLabel(){return kg(Math.max(0,this.enteredGrams-this.knownGrams));}
  get invalid(){return this.busy||!this.missing||this.enteredGrams<=this.knownGrams||this.enteredGrams>1000000;}
  get groupRows(){return this.groups.map(g=>({...g, weightLabel:kg(g.weight_grams), residualLabel:kg(g.residual_grams)}));}
  async load(){
    const seat=this.args.seat.number;
    this.busy=true;this.error="";this.loadedSeat=seat;this.open=true;
    this.selected=[];this.weight="";this.fish=[];this.groups=[];this.requestKey=key();
    try{
      const data=await ajax(`/giai-dau/${this.args.data.id}/bulk-weight-candidates.json`,{data:{seat}});
      if(!this.isDestroying&&!this.isDestroyed&&seat===this.args.seat.number){this.fish=data.fish||[];this.groups=data.groups||[];}
    }catch(e){this.error=this.message(e);}finally{this.busy=false;}
  }
  message(e){return e?.jqXHR?.responseJSON?.errors?.join(". ")||e?.responseJSON?.errors?.join(". ")||e?.message||"Không thực hiện được. Hãy thử lại.";}
  @action async toggle(){
    if(this.busy)return;
    if(this.visible){if(this.selected.length&&!window.confirm("Đóng cửa sổ cân tổng chưa lưu?"))return;this.open=false;return;}
    await this.load();
  }
  @action choose(id,e){
    if(this.busy)return;
    this.selected=e.target.checked?[...new Set([...this.selected,id])]:this.selected.filter(x=>x!==id);
    this.requestKey=key();
  }
  @action selectMissing(){
    // Never auto-select across shifts. An explicit confirmation is required.
    if(!window.confirm("Chọn tất cả cá chưa cân riêng và chưa thuộc lượt cân tổng của ô này? Kiểm tra lại đúng ca trước khi lưu."))return;
    this.selected=this.fish.filter(r=>r.bulk_selectable&&r.weight_grams==null).map(r=>r.id);this.requestKey=key();
  }
  @action selectAll(){
    if(!window.confirm("Chọn tất cả cá đủ thời gian của ô chưa thuộc lượt cân tổng, gồm cả cá đã cân riêng? Kiểm tra đúng ca."))return;
    this.selected=this.fish.filter(r=>r.bulk_selectable).map(r=>r.id);this.requestKey=key();
  }
  @action clear(){this.selected=[];this.requestKey=key();}
  @action setWeight(e){this.weight=e.target.value;this.requestKey=key();}
  @action individual(row){
    if(this.busy||!row.canIndividual)return;
    if(this.selected.length&&!window.confirm("Bỏ lựa chọn cân tổng chưa lưu để cân riêng con cá này?"))return;
    this.open=false;
    this.args.onIndividual(row);
  }
  @action async save(e){
    e.preventDefault();
    if(this.invalid||!this.visible)return;
    if(!window.confirm(`Xác nhận cân chung ${this.selected.length} con của ô ${this.args.seat.number}, tổng ${kg(this.enteredGrams)}? Đã cân riêng ${this.knownLabel}; chỉ cộng thêm ${this.residualLabel}.`))return;
    this.busy=true;this.error="";
    try{
      await ajax(`/giai-dau/${this.args.data.id}/bulk-weights.json`,{type:"POST",data:{seat:this.args.seat.number,fish_ids_json:JSON.stringify(this.selected),weight_kg:String(this.enteredGrams/1000),request_key:this.requestKey}});
      // Reload the candidates before accepting any additional operation.
      await this.load();await this.args.onRefresh();
    }catch(e){this.error=this.message(e);}finally{this.busy=false;}
  }
  @action async voidGroup(id){
    if(this.busy)return;
    const reason=window.prompt("Hủy cân tổng (không hủy đầu cá hay lượt cân riêng). Nhập lý do 3–200 ký tự:");
    if(!reason||reason.trim().length<3||reason.trim().length>200)return;
    this.busy=true;this.error="";
    try{
      await ajax(`/giai-dau/${this.args.data.id}/bulk-weights/${id}/void.json`,{type:"POST",data:{reason}});
      await this.load();await this.args.onRefresh();
    }catch(e){this.error=this.message(e);}finally{this.busy=false;}
  }

  <template>
    <div class="sl-bulk-weight">
      <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.toggle}}>{{if this.visible "− Đóng cân tổng kết" "⚖ Cân tổng kết"}}</button>
      {{#if this.visible}}
        {{#if this.error}}<p class="sl-bulk-error" role="alert">{{this.error}}</p>{{/if}}
        {{#if this.busy}}<p role="status">Đang cập nhật…</p>{{/if}}
        <form class="sl-bulk-form" {{on "submit" this.save}}>
          <p class="sl-muted">Chọn đúng cá của ca cần cân. Cân chung giỏ có thể gồm cá đã cân riêng; hệ thống chỉ cộng phần chênh lệch. Chỉ cân riêng cá cần xét hạng mục cá lớn/nhỏ; không báo lại đầu cá.</p>
          <div class="sl-bulk-actions">
            <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.selectMissing}}>Chọn cá chưa cân</button>
            <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.selectAll}}>Chọn cả giỏ</button>
            <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" this.clear}}>Bỏ chọn</button>
          </div>
          <div class="sl-bulk-fish">
            {{#each this.rows key="id" as |r|}}
              <div class="sl-bulk-fish-row">
                <label><input type="checkbox" checked={{r.selected}} disabled={{if r.bulk_selectable this.busy true}} {{on "change" (fn this.choose r.id)}} />
                  <span><strong>#{{r.id}} · {{r.species}} · {{r.label}}</strong><small>{{r.caught_label}}{{#if r.in_bulk_weight}} · Đã thuộc cân tổng{{/if}}</small></span></label>
                {{#if r.canIndividual}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.individual r)}}>Cân riêng</button>{{/if}}
              </div>
            {{else}}<p>Chưa có cá đã báo tại ô này.</p>{{/each}}
          </div>
          <label>Tổng cân thực tế của cá đã chọn (kg)<input type="number" min="0.001" max="1000" step="0.001" inputmode="decimal" required value={{this.weight}} disabled={{this.busy}} {{on "input" this.setWeight}} /></label>
          <div class="sl-bulk-summary"><span>Đã chọn: <b>{{this.selected.length}} con</b></span><span>Đã cân riêng: <b>{{this.knownLabel}}</b></span><span>Cộng thêm: <b>{{this.residualLabel}}</b></span></div>
          <button class="sl-btn sl-primary" type="submit" disabled={{this.invalid}}>Lưu cân tổng</button>
        </form>
        {{#each this.groupRows key="id" as |g|}}
          <div class="sl-bulk-group"><span><strong>Cân tổng #{{g.id}} · {{g.fish_count}} con · {{g.weightLabel}}</strong><small>{{g.time_label}} · Phần chưa phân bổ {{g.residualLabel}}</small></span><button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.voidGroup g.id)}}>Hủy</button></div>
        {{/each}}
      {{/if}}
    </div>
  </template>
}
