import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";

const titles = {
  biggest: "Cá to nhất",
  smallest: "Cá nhỏ nhất",
  most: "Nhiều cá nhất",
  total: "Tổng trọng lượng lớn nhất",
  first: "Cá lên đầu tiên",
  last: "Cá lên cuối cùng",
  nearest: "Cá gần trọng lượng quy định",
  encouragement: "Giải khuyến khích",
  custom: "",
};
const autoKinds = ["biggest", "smallest", "most", "total", "first", "last", "nearest"];
const manualKinds = ["total","first","last"];
const isAuto = row => autoKinds.includes(row.kind) && (!manualKinds.includes(row.kind) || row.decision_mode==="automatic");

export default class SoraeAwardEditor extends Component {
  @tracked items = [];
  @tracked addOpen = false;
  @tracked selectedKind = "biggest";
  @tracked expandedKeys = [];
  nextId = 0;

  constructor(...args) {
    super(...args);
    const configured = this.args.categories;
    this.items = configured?.length ? configured.map((row) => ({ ...row, species: row.species || "", ...(row.kind==="most"?{species_scope:row.species_scope||"common"}:{}), target_kg: row.target_grams ? row.target_grams / 1000 : "", min_kg: row.min_weight_grams == null ? "" : String(row.min_weight_grams / 1000), max_kg: row.max_weight_grams == null ? "" : String(row.max_weight_grams/1000), pointsText: Object.entries(row.species_points || {}).map(([name,score])=>name+"="+score).join("\n"), priority: row.priority ?? "", tie_break: row.tie_break || "earliest" })) :
      ["biggest", "smallest"].map((kind) => ({ key: kind, kind, title: titles[kind], prize: "", criteria: "" }));
  }

  get payload() { return JSON.stringify(this.items.map(({target_kg, min_kg, max_kg, pointsText, ...row}) => ({...row, max_weight_grams: max_kg == null || max_kg === "" ? null : Math.round(Number(max_kg)*1000), species_points: row.kind==="most" ? (pointsText||"") : null, ...(manualKinds.includes(row.kind)?{decision_mode:row.decision_mode||"manual"}:{}), target_grams: row.kind === "nearest" ? Math.round(Number(target_kg) * 1000) : null, min_weight_grams: min_kg == null || min_kg === "" ? null : Math.round(Number(min_kg)*1000), priority: row.priority ? Number(row.priority) : null, tie_break: row.tie_break || "earliest"}))); }
  get full() { return this.items.length >= 20; }
  get last() { return this.items.length <= 1; }
  get orderedItems() {
    return [...this.items].sort((a,b)=>{
      const priority=r=>isAuto(r)?(Number(r.priority)||autoKinds.indexOf(r.kind)+1):100;
      return priority(a)-priority(b);
    });
  }
  get rows() {
    const ordered=this.orderedItems;
    const autoCount=ordered.filter(r=>isAuto(r)).length;
    return ordered.map((row,i) => ({ ...row, number:i+1, open:this.expandedKeys.includes(row.key),
      noUp:i===0||i>=autoCount, noDown:i>=autoCount-1, manual: !isAuto(row), isMost: row.kind==="most", scopeAll:row.species_scope==="all", scopeCommon:row.species_scope==="common", scopeSpecific:row.species_scope==="specific", nearest: row.kind === "nearest", tieLatest: row.tie_break === "latest", tieEarliest: row.tie_break !== "latest" }));
  }
  @action toggleAdd(){this.addOpen=!this.addOpen;}
  @action selectKind(e){this.selectedKind=e.target.value;}
  @action addSelected(){this.add(this.selectedKind);this.addOpen=false;}
  @action toggleRow(key){this.expandedKeys=this.expandedKeys.includes(key)?this.expandedKeys.filter(k=>k!==key):[...this.expandedKeys,key];}
  @action revealInvalid(key){if(!this.expandedKeys.includes(key))this.expandedKeys=[...this.expandedKeys,key];}
  @action move(key,direction){
    if(this.args.locked)return;
    const rows=this.orderedItems, i=rows.findIndex(r=>r.key===key), j=i+direction;
    if(i<0||j<0||j>=rows.length||!isAuto(rows[i])||!isAuto(rows[j]))return;
    [rows[i],rows[j]]=[rows[j],rows[i]];
    // Keep persisted array order stable; explicit priority changes only when requested.
    const priorities=new Map(rows.filter(r=>isAuto(r)).map((r,index)=>[r.key,index+1]));
    this.items=this.items.map(r=>priorities.has(r.key)?{...r,priority:priorities.get(r.key)}:r);
  }
  get choices() {
    return Object.keys(titles).map((kind) => ({
      kind, label: kind === "custom" ? "Giải tùy chỉnh" : titles[kind],
      disabled: this.full
    }));
  }

  @action add(kind) {
    if (this.args.locked || this.full) { return; }
    let key = kind;
    if (!autoKinds.includes(kind) || this.items.some((r) => r.key === kind)) {
      do { key = (autoKinds.includes(kind) ? kind + "-" : "manual-") + (++this.nextId); } while (this.items.some((r) => r.key === key));
    }
    this.items = [...this.items, { key, kind, title: titles[kind], prize: "", criteria: "", species: "", target_kg: "", ...(kind==="most"?{species_scope:"all",min_kg:"0"}:{}), ...(manualKinds.includes(kind)?{decision_mode:"manual"}:{}) }];
    this.expandedKeys=[...this.expandedKeys,key];
  }

  @action remove(key) {
    if (this.args.locked || this.last) { return; }
    this.items = this.items.filter((row) => row.key !== key);
  }

  @action toggleStrict(key,event){
    if(this.args.locked)return;
    this.items=this.items.map(row=>row.key===key?{...row,strict_min:event.target.checked}:row);
  }
  @action change(key, field, event) {
    if (this.args.locked && field !== "prize") { return; }
    this.items = this.items.map((row) => row.key === key ? { ...row, [field]: event.target.value, ...(field==="species_scope"&&event.target.value==="all"?{species:""}:{}) } : row);
  }

  <template>
    <fieldset class="sorae-award-editor">
      <legend>Hạng mục trao giải ({{this.items.length}}/20)</legend>
      <input type="hidden" name="award_categories_json" value={{this.payload}} />
      {{#if @locked}}<p class="sorae-note">Thể thức đã khóa; chỉ sửa nội dung phần thưởng.</p>{{else if @singleAward}}<p class="sorae-note">Xét giải từ trên xuống theo thứ tự ưu tiên.</p>{{/if}}
      {{#each this.rows key="key" as |row|}}
        <article class="sorae-award-edit-row" {{on "invalid" (fn this.revealInvalid row.key) capture=true}}>
          <div class="sorae-award-edit-head">
            <span class="sorae-award-order">{{row.number}}</span><div class="sorae-award-row-title"><strong>{{if row.title row.title "Giải tùy chỉnh"}}</strong><span>{{if row.prize row.prize "Chưa nhập phần thưởng"}}</span><small class="sorae-award-type">{{if row.manual "Chủ hồ xác nhận" "Tự động"}}</small></div>
            <div class="sorae-award-row-actions">
              {{#unless @locked}}{{#unless row.manual}}<button class="btn" type="button" disabled={{row.noUp}} aria-label="Tăng ưu tiên" {{on "click" (fn this.move row.key -1)}}>↑</button><button class="btn" type="button" disabled={{row.noDown}} aria-label="Giảm ưu tiên" {{on "click" (fn this.move row.key 1)}}>↓</button>{{/unless}}{{/unless}}
              <button class="btn" type="button" aria-label={{if row.open "Thu gọn hạng mục" "Sửa hạng mục"}} title={{if row.open "Thu gọn" "Sửa"}} {{on "click" (fn this.toggleRow row.key)}}>{{if row.open "−" "✎"}}</button>
              {{#unless @locked}}<button class="btn sorae-award-remove" type="button" aria-label="Xóa hạng mục" title="Xóa" disabled={{this.last}} {{on "click" (fn this.remove row.key)}}>×</button>{{/unless}}
            </div>
          </div>
          <div class="sorae-award-fields" hidden={{if row.open false true}}>
            <div class="sorae-form-grid">
              <label>Tên hạng mục
                <input type="text" required maxlength="100" disabled={{@locked}} value={{row.title}} {{on "input" (fn this.change row.key "title")}} placeholder="Ví dụ: Cá lên sớm nhất" />
              </label>
              {{#if row.manual}}
                <label>Tiêu chí trao giải
                  <input type="text" maxlength="500" disabled={{@locked}} value={{row.criteria}} {{on "input" (fn this.change row.key "criteria")}} placeholder="Ví dụ: Do trọng tài xác nhận" />
                </label>
              {{else}}
                {{#if row.isMost}}<label>Loại cá tính đầu cá
                  <select disabled={{@locked}} {{on "change" (fn this.change row.key "species_scope")}}>
                    <option value="all" selected={{row.scopeAll}}>Mọi loại cá (kể cả chưa ghi loại)</option>
                    <option value="common" selected={{row.scopeCommon}}>Theo loại cá tính giải chung (lọc thêm nếu nhập)</option>
                    <option value="specific" selected={{row.scopeSpecific}}>Chỉ loại cá riêng của hạng mục</option>
                  </select></label>{{/if}}
                {{#unless row.scopeAll}}<label>Loại cá riêng của hạng mục (trống = mọi cá hợp lệ)
                  <input maxlength="80" disabled={{@locked}} value={{row.species}} {{on "input" (fn this.change row.key "species")}} placeholder="Ví dụ: Cá trắm" required={{row.scopeSpecific}} />
                </label>{{/unless}}
                <label>Ngưỡng cân riêng (kg; trống = theo chung; 0 = không yêu cầu cân)<input type="number" min="0" max="1000" step="0.001" disabled={{@locked}} value={{row.min_kg}} {{on "input" (fn this.change row.key "min_kg")}} /></label>
                <label><input type="checkbox" disabled={{@locked}} checked={{row.strict_min}} {{on "change" (fn this.toggleStrict row.key)}} /> Phải lớn hơn ngưỡng tối thiểu (không tính bằng ngưỡng)</label>
                <label>Trọng lượng tối đa (kg; trống = không giới hạn)<input type="number" min="0.001" max="1000" step="0.001" disabled={{@locked}} value={{row.max_kg}} {{on "input" (fn this.change row.key "max_kg")}} /></label>
                {{#if row.isMost}}<label>Điểm quy đổi theo loài (mỗi dòng Tên cá=điểm; trống = đếm cá như cũ)<textarea rows="3" maxlength="2000" disabled={{@locked}} value={{row.pointsText}} {{on "input" (fn this.change row.key "pointsText")}} placeholder="Cá Chép=1"></textarea></label>{{/if}}
                <label>Ưu tiên trao giải (1 cao nhất, trống = mặc định)<input type="number" min="1" max="20" step="1" disabled={{@locked}} value={{row.priority}} {{on "input" (fn this.change row.key "priority")}} /></label>
                <label>Khi bằng thành tích<select disabled={{@locked}} {{on "change" (fn this.change row.key "tie_break")}}><option value="earliest" selected={{row.tieEarliest}}>Đạt sớm hơn</option><option value="latest" selected={{row.tieLatest}}>Đạt muộn hơn</option></select></label>
                {{#if row.nearest}}
                  <label>Trọng lượng mục tiêu (kg)<input type="number" min="0.001" max="1000" step="0.001" required disabled={{@locked}} value={{row.target_kg}} {{on "input" (fn this.change row.key "target_kg")}} /></label>
                {{/if}}
              {{/if}}
            </div>
          <label>Phần thưởng
            <input type="text" maxlength="250" value={{row.prize}} {{on "input" (fn this.change row.key "prize")}} placeholder="Ví dụ: 1.000.000đ hoặc 2 ca câu miễn phí" />
          </label>
          </div>
        </article>
      {{/each}}
      {{#unless @locked}}
        {{#if this.addOpen}}<div class="sorae-award-add">
          <label>Tiêu chí hạng mục<select aria-label="Tiêu chí hạng mục" value={{this.selectedKind}} {{on "change" this.selectKind}}>
            {{#each this.choices as |choice|}}<option value={{choice.kind}}>{{choice.label}}</option>{{/each}}
          </select></label><button class="btn btn-primary" type="button" {{on "click" this.addSelected}}>Thêm</button>
        </div>{{/if}}
        <button class="btn sorae-award-add-button" type="button" disabled={{this.full}} {{on "click" this.toggleAdd}}>{{if this.addOpen "Hủy thêm" "+ Thêm hạng mục trao giải"}}</button>
      {{/unless}}
    </fieldset>
  </template>
}
