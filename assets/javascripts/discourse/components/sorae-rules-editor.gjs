import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { compressPhoto } from "../lib/sorae-photo";
import RulesContent, { ruleTextClass } from "./sorae-rules-content";

const sizes = [["small","Nhỏ"],["normal","Thường"],["large","Lớn"],["headline","Tiêu đề"]];
const colors = [["default","Mặc định"],["teal","Xanh ngọc"],["red","Đỏ"],["blue","Xanh dương"],["amber","Vàng"],["green","Xanh lá"]];
const aligns = [["left","Trái"],["center","Giữa"],["right","Phải"]];
const options = (choices, current) => choices.map(([value, label]) => ({value, label, selected: value === current}));

export default class RulesEditor extends Component {
  @tracked items = [];
  @tracked busy = false;
  @tracked error = "";
  nextId = 0;
  constructor(...args) {
    super(...args);
    const initial = this.args.blocks?.length ? this.args.blocks : [{type:"text", text:this.args.plain || "", size:"normal",color:"default",align:"left"}];
    this.items = initial.map((b) => ({...b, key: ++this.nextId}));
  }
  get plain() { return this.items.filter((b) => b.type === "text").map((b) => b.text || "").join("\n\n"); }
  get payload() { return JSON.stringify(this.items.map(({key, url, ...block}) => block)); }
  get maxRows() { return this.items.length >= 40; }
  get maxPhotos() { return this.items.filter((b) => b.type === "image").length >= 4 || this.maxRows || this.busy; }
  get rows() {
    return this.items.map((b, i) => ({...b, image:b.type === "image", css:ruleTextClass(b),
      sizes:options(sizes,b.size || "normal"), colors:options(colors,b.color || "default"), aligns:options(aligns,b.align || "left"),
      first:i===0, last:i===this.items.length-1, preview: b.data || b.url
    }));
  }
  get previewBlocks() { return this.items.map((b) => ({...b, url:b.data || b.url})); }
  @action addText() {
    if (!this.maxRows && !this.busy) { this.items = [...this.items, {key:++this.nextId,type:"text",text:"",size:"normal",color:"default",align:"left"}]; }
  }
  @action async addPhoto(e) {
    const file = e.target.files?.[0]; e.target.value = "";
    if (!file || this.maxPhotos) { return; }
    this.busy = true; this.error = ""; this.args.onBusy?.(true);
    try {
      const result = await compressPhoto(file, {maxBytes: 270 * 1024});
      if (this.isDestroying || this.isDestroyed) { return; }
      this.items = [...this.items, {key:++this.nextId,type:"image",data:result.data,caption:""}];
    } catch (error) { this.error = error.message || "Không thể nén ảnh điều lệ."; }
    finally {
      if (!this.isDestroying && !this.isDestroyed) { this.busy = false; this.args.onBusy?.(false); }
    }
  }
  @action change(key, field, e) {
    const value = e.target.type === "checkbox" ? e.target.checked : e.target.value;
    this.items = this.items.map((b) => b.key === key ? {...b, [field]:value} : b);
  }
  @action move(key, direction) {
    const i = this.items.findIndex((b) => b.key === key), j = i + direction;
    if (i < 0 || j < 0 || j >= this.items.length) { return; }
    const rows = [...this.items]; [rows[i],rows[j]] = [rows[j],rows[i]]; this.items = rows;
  }
  @action remove(key) {
    this.items = this.items.filter((b) => b.key !== key);
    if (!this.items.some((b) => b.type === "text")) { this.addText(); }
  }
  <template>
    <fieldset class="sorae-rules-editor">
      <legend>Điều lệ thi đấu</legend>
      <p class="sorae-note">Định dạng từng đoạn văn, chèn ảnh và sắp xếp thứ tự. Tối đa 10.000 ký tự, 40 đoạn và 4 ảnh. Ảnh không bắt buộc.</p>
      {{#if this.error}}<p class="sorae-error" role="alert">{{this.error}}</p>{{/if}}
      <input type="hidden" name="rules" value={{this.plain}} />
      <input type="hidden" name="rules_editor_json" value={{this.payload}} />
      {{#each this.rows key="key" as |b|}}
        <article class="sorae-rule-edit-block">
          <div class="sorae-rule-toolbar">
            <strong>{{if b.image "Ảnh" "Đoạn văn"}}</strong>
            <button type="button" class="btn" disabled={{b.first}} {{on "click" (fn this.move b.key -1)}} aria-label="Đưa lên">↑</button>
            <button type="button" class="btn" disabled={{b.last}} {{on "click" (fn this.move b.key 1)}} aria-label="Đưa xuống">↓</button>
            <button type="button" class="btn" {{on "click" (fn this.remove b.key)}}>Gỡ</button>
          </div>
          {{#if b.image}}
            <img class="sorae-rule-preview-image" src={{b.preview}} alt="Ảnh điều lệ" />
            <label>Chú thích ảnh <input value={{b.caption}} maxlength="200" {{on "input" (fn this.change b.key "caption")}} /></label>
          {{else}}
            <div class="sorae-rule-format">
              <label>Cỡ chữ<select {{on "change" (fn this.change b.key "size")}}>{{#each b.sizes as |o|}}<option value={{o.value}} selected={{o.selected}}>{{o.label}}</option>{{/each}}</select></label>
              <label>Màu chữ<select {{on "change" (fn this.change b.key "color")}}>{{#each b.colors as |o|}}<option value={{o.value}} selected={{o.selected}}>{{o.label}}</option>{{/each}}</select></label>
              <label>Căn chữ<select {{on "change" (fn this.change b.key "align")}}>{{#each b.aligns as |o|}}<option value={{o.value}} selected={{o.selected}}>{{o.label}}</option>{{/each}}</select></label>
              <div class="sorae-rule-toggles">
                <label><input type="checkbox" checked={{b.bold}} {{on "change" (fn this.change b.key "bold")}} /> Đậm</label>
                <label><input type="checkbox" checked={{b.italic}} {{on "change" (fn this.change b.key "italic")}} /> Nghiêng</label>
                <label><input type="checkbox" checked={{b.underline}} {{on "change" (fn this.change b.key "underline")}} /> Gạch chân</label>
              </div>
            </div>
            <textarea class={{b.css}} rows="5" value={{b.text}} maxlength="10000" placeholder="Nhập điều lệ hoặc tiêu đề…" aria-label="Nội dung đoạn văn" {{on "input" (fn this.change b.key "text")}}></textarea>
          {{/if}}
        </article>
      {{/each}}
      <div class="sorae-actions">
        <button type="button" class="btn" disabled={{this.maxRows}} {{on "click" this.addText}}>+ Thêm đoạn văn</button>
        <label class="sorae-rule-upload">+ Chèn ảnh <input type="file" accept="image/*" disabled={{this.maxPhotos}} {{on "change" this.addPhoto}} /></label>
      </div>
      {{#if this.busy}}<p role="status">Đang nén ảnh…</p>{{/if}}
      <details><summary>Xem trước điều lệ</summary><RulesContent @blocks={{this.previewBlocks}} @plain={{this.plain}} /></details>
    </fieldset>
  </template>
}
