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

export default class SoraeAwardEditor extends Component {
  @tracked items = [];
  @tracked newest=null;
  nextId = 0;

  constructor(...args) {
    super(...args);
    const configured = this.args.categories;
    this.items = configured?.length ? configured.map((row) => ({ ...row, species: row.species || "", target_kg: row.target_grams ? row.target_grams / 1000 : "", min_kg: row.min_weight_grams == null ? "" : String(row.min_weight_grams / 1000), priority: row.priority ?? "", tie_break: row.tie_break || "earliest" })) :
      ["biggest", "smallest"].map((kind) => ({ key: kind, kind, title: titles[kind], prize: "", criteria: "" }));
  }

  get payload() { return JSON.stringify(this.items.map(({target_kg, min_kg, ...row}) => ({...row, target_grams: row.kind === "nearest" ? Math.round(Number(target_kg) * 1000) : null, min_weight_grams: min_kg == null || min_kg === "" ? null : Math.round(Number(min_kg)*1000), priority: row.priority ? Number(row.priority) : null, tie_break: row.tie_break || "earliest"}))); }
  get full() { return this.items.length >= 20; }
  get last() { return this.items.length <= 1; }
  get rows() {
    return this.items.map((row) => ({ ...row, fresh: row.key===this.newest, manual: !autoKinds.includes(row.kind), nearest: row.kind === "nearest", tieLatest: row.tie_break === "latest", tieEarliest: row.tie_break !== "latest" }));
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
    this.newest=key;
    this.items = [...this.items, { key, kind, title: titles[kind], prize: "", criteria: "", species: "", target_kg: "" }];
  }

  @action remove(key) {
    if (this.args.locked || this.last) { return; }
    this.items = this.items.filter((row) => row.key !== key);
  }

  @action change(key, field, event) {
    if (this.args.locked && field !== "prize") { return; }
    this.items = this.items.map((row) => row.key === key ? { ...row, [field]: event.target.value } : row);
  }

  <template>
    <fieldset class="sorae-award-editor">
      <legend>Hạng mục trao giải ({{this.items.length}})</legend>
      <input type="hidden" name="award_categories_json" value={{this.payload}} />
      {{#unless @locked}}
        <p class="sorae-note">Chọn nhiều hạng mục trong cùng một giải. Chọn tiêu chí và loại cá riêng cho mỗi hạng mục tự động. Nếu có nhiều loại cá, để trống bộ lọc loại cá chung phía trên.</p>
        <div class="sorae-award-add">
          {{#each this.choices as |choice|}}
            <button class="btn" type="button" disabled={{choice.disabled}} {{on "click" (fn this.add choice.kind)}}>+ {{choice.label}}</button>
          {{/each}}
        </div>
      {{else}}
        <p class="sorae-note">Thể thức đã khóa. Có thể sửa phần thưởng nhưng không đổi danh sách hay tiêu chí hạng mục.</p>
      {{/unless}}
      {{#each this.rows key="key" as |row|}}
        <details class="sorae-award-edit-row" open={{row.fresh}}><summary>{{if row.title row.title "Giải tùy chỉnh"}} · {{row.prize}}</summary>
          <div class="sorae-award-edit-head">
            <strong>{{if row.title row.title "Giải tùy chỉnh"}}</strong>
            <span class="sorae-award-type">{{if row.manual "Chủ hồ xác nhận" "Tự động"}}</span>
            {{#unless @locked}}
              <button class="btn" type="button" disabled={{this.last}} {{on "click" (fn this.remove row.key)}}>Bỏ</button>
            {{/unless}}
          </div>
            <div class="sorae-form-grid">
              <label>Tên hạng mục
                <input type="text" required maxlength="100" disabled={{@locked}} value={{row.title}} {{on "input" (fn this.change row.key "title")}} placeholder="Ví dụ: Cá lên sớm nhất" />
              </label>
              {{#if row.manual}}
                <label>Tiêu chí trao giải
                  <input type="text" maxlength="500" disabled={{@locked}} value={{row.criteria}} {{on "input" (fn this.change row.key "criteria")}} placeholder="Ví dụ: Do trọng tài xác nhận" />
                </label>
              {{else}}
                <label>Loại cá riêng của hạng mục (trống = mọi cá hợp lệ)
                  <input maxlength="80" disabled={{@locked}} value={{row.species}} {{on "input" (fn this.change row.key "species")}} placeholder="Ví dụ: Cá trắm" />
                </label>
                <label>Ngưỡng cân riêng (kg; trống = theo chung; 0 = không yêu cầu cân)<input type="number" min="0" max="1000" step="0.001" disabled={{@locked}} value={{row.min_kg}} {{on "input" (fn this.change row.key "min_kg")}} /></label>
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
        </details>
      {{/each}}
      {{#unless @locked}}<p class="sorae-note">Tối đa 20 hạng mục. Giải thủ công được xác nhận theo ô khi đang tổng kết hoặc đã trao giải.</p>{{/unless}}
    </fieldset>
  </template>
}
