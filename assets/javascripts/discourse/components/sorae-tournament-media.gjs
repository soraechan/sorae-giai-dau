import { draftForm, scopeFor, clearDraft } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";
import { compressPhoto } from "../lib/sorae-photo";

export default class TournamentMedia extends Component {
  get draftScope(){return scopeFor(this,this.args.data.id);}
  @tracked kind = "event_logo";
  @tracked data = "";
  @tracked preview = "";
  @tracked error = "";
  @tracked busy = false;
  @tracked success = "";
  @tracked caption = "";
  sequence = 0;

  get logos() {
    return [this.args.data.event_logo, this.args.data.pond_logo].filter(Boolean).map((m) => ({...m, label: m.kind === "event_logo" ? "Logo giải câu" : "Logo hồ câu" }));
  }
  get photos() { return this.args.data.award_photos || []; }
  get hasMedia() { return this.photos.length > 0 || this.args.manage; }
  get isAward() { return this.kind === "award_photo"; }
  get isEventLogo() { return this.kind === "event_logo"; }
  get isPondLogo() { return this.kind === "pond_logo"; }
  get disabled() { return this.busy || !this.data; }

  willDestroy() { super.willDestroy(); this.sequence++; }

  @action chooseKind(e) {
    this.kind = e.target.value;
    this.data = "";
    this.preview = "";
    this.caption = "";
    this.error = "";
    this.success = "";
    this.sequence++;
  }
  @action changeCaption(e) { this.caption = e.target.value; }

  @action async selectPhoto(e) {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file || this.busy) { return; }
    const seq = ++this.sequence;
    this.busy = true;
    this.data = ""; this.preview = ""; this.error = ""; this.success = "";
    try {
      const compressed = await compressPhoto(file, { transparent: !this.isAward });
      if (seq !== this.sequence || this.isDestroying || this.isDestroyed) { return; }
      this.data = compressed.data;
      this.preview = compressed.width + " × " + compressed.height + " · " + Math.ceil(compressed.bytes / 1024) + " KB";
    } catch (error) {
      if (seq === this.sequence) { this.error = error.message || "Không thể đọc ảnh."; }
    } finally { if (seq === this.sequence) { this.busy = false; } }
  }

  @action async add(e) {
    e.preventDefault();
    if (this.disabled) { return; }
    const form=e.currentTarget;
    this.busy = true; this.error = ""; this.success = "";
    try {
      await ajax("/giai-dau/" + this.args.data.id + "/media.json", {
        type: "POST", data: { kind: this.kind, photo_data: this.data, caption: this.caption }
      });
      clearDraft(form); this.data = ""; this.preview = ""; this.caption = ""; this.success = "Đã lưu hình ảnh.";
      await this.args.onRefresh?.();
    } catch (error) {
      this.error = error?.jqXHR?.responseJSON?.errors?.join(". ") || error?.responseJSON?.errors?.join(". ") || "Không tải được ảnh.";
    } finally { this.busy = false; }
  }

  @action async remove(id) {
    if (this.busy || !window.confirm("Gỡ ảnh này khỏi giải câu?")) { return; }
    this.busy = true; this.error = ""; this.success = "";
    try {
      await ajax("/giai-dau/" + this.args.data.id + "/media/" + id + ".json", { type: "DELETE" });
      this.success = "Đã gỡ ảnh.";
      await this.args.onRefresh?.();
    } catch (error) {
      this.error = error?.jqXHR?.responseJSON?.errors?.join(". ") || "Không gỡ được ảnh.";
    } finally { this.busy = false; }
  }

  <template>
    {{#if this.hasMedia}}
      <section class="sorae-media-panel">
        {{#if @manage}}
          <details class="sorae-media-manager">
            <summary>Quản lý logo và ảnh trao giải</summary>
            {{#if this.error}}<p class="sorae-media-error" role="alert">{{this.error}}</p>{{/if}}
            {{#if this.success}}<p role="status">{{this.success}}</p>{{/if}}
            <div class="sorae-media-logos-list">
              {{#each this.logos as |m|}}
                <div><img src={{m.url}} alt={{m.label}} /><span>{{m.label}}</span><button class={{if @live "sl-btn" "btn"}} type="button" disabled={{this.busy}} {{on "click" (fn this.remove m.id)}}>Gỡ</button></div>
              {{/each}}
            </div>
            <form class="sorae-media-form" {{draftForm this.draftScope "media" true}} {{on "submit" this.add}}>
              <label>Loại hình ảnh
                <select name="kind" disabled={{this.busy}} {{on "change" this.chooseKind}}>
                  <option value="event_logo" selected={{this.isEventLogo}}>Logo giải câu</option>
                  <option value="pond_logo" selected={{this.isPondLogo}}>Logo hồ câu</option>
                  <option value="award_photo" selected={{this.isAward}}>Ảnh trao giải</option>
                </select>
              </label>
              <label>Chọn ảnh
                <input type="file" accept="image/*" disabled={{this.busy}} {{on "change" this.selectPhoto}} />
              </label>
              {{#if this.isAward}}
                <label>Chụp ảnh trao giải
                  <input type="file" accept="image/*" capture="environment" disabled={{this.busy}} {{on "change" this.selectPhoto}} />
                </label>
                <label>Chú thích (không bắt buộc)
                  <input name="caption" maxlength="200" value={{this.caption}} {{on "input" this.changeCaption}} />
                </label>
              {{/if}}
              {{#if this.data}}<div class="sorae-media-preview"><img src={{this.data}} alt="Xem trước ảnh" /><span>{{this.preview}}</span></div>{{/if}}
              <button type="submit" class={{if @live "sl-btn sl-primary" "btn btn-primary"}} disabled={{this.disabled}}>{{if this.busy "Đang xử lý…" "Lưu ảnh"}}</button>
            </form>
            <p>Logo mới thay logo cũ cùng loại. Tối đa 12 ảnh trao giải; ảnh và logo công khai. Có thể cập nhật sau khi giải kết thúc.</p>
          </details>
        {{/if}}
        {{#if this.photos.length}}
          <h2>Hình ảnh trao giải</h2>
          <div class="sorae-award-gallery">
            {{#each this.photos as |m|}}
              <figure>
                <a href={{m.url}} target="_blank" rel="noopener noreferrer"><img src={{m.url}} loading="lazy" alt={{if m.caption m.caption "Hình ảnh trao giải"}} /></a>
                {{#if m.caption}}<figcaption>{{m.caption}}</figcaption>{{/if}}
                {{#if @manage}}<button type="button" class={{if @live "sl-btn" "btn"}} disabled={{this.busy}} {{on "click" (fn this.remove m.id)}}>Gỡ ảnh</button>{{/if}}
              </figure>
            {{/each}}
          </div>
        {{/if}}
      </section>
    {{/if}}
  </template>
}
