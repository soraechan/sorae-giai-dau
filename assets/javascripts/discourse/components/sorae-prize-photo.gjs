import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { ajax } from "discourse/lib/ajax";
import { compressPhoto } from "../lib/sorae-photo";

export default class PrizePhoto extends Component {
  @tracked busy = false;
  @tracked error = "";
  @action async upload(e) {
    const file = e.target.files?.[0]; e.target.value = "";
    if (!file || this.busy || !this.args.manage) { return; }
    this.busy = true; this.error = "";
    try {
      const photo = await compressPhoto(file);
      await ajax(`/giai-dau/${this.args.eventId}/media.json`, {type:"POST",data:{kind:"prize_photo",award_key:this.args.award.key,photo_data:photo.data}});
      await this.args.onRefresh?.();
    } catch (e) { this.error = e?.jqXHR?.responseJSON?.errors?.join(". ") || e.message || "Không tải được ảnh phần thưởng."; }
    finally { this.busy = false; }
  }
  @action async remove() {
    if (this.busy || !this.args.manage || !this.args.award.prize_photo || !window.confirm("Gỡ ảnh phần thưởng này?")) { return; }
    this.busy = true; this.error = "";
    try {
      await ajax(`/giai-dau/${this.args.eventId}/media/${this.args.award.prize_photo.id}.json`,{type:"DELETE"});
      await this.args.onRefresh?.();
    } catch (e) { this.error = e?.jqXHR?.responseJSON?.errors?.join(". ") || "Không gỡ được ảnh."; }
    finally { this.busy = false; }
  }
  <template>
    {{#unless @hideImage}}{{#if @award.prize_photo}}
      <a href={{@award.prize_photo.url}} target="_blank" rel="noopener noreferrer" class="sorae-prize-photo">
        <img src={{@award.prize_photo.url}} alt={{@award.title}} loading="lazy" />
      </a>
    {{/if}}
    {{/unless}}
    {{#if @manage}}
      <details class="sorae-prize-photo-drawer"><summary>Quản lý ảnh phần thưởng</summary><div class="sorae-prize-photo-controls">
        <label>{{if @award.prize_photo "Thay ảnh phần thưởng" "Thêm ảnh phần thưởng (tùy chọn)"}}
          <input type="file" accept="image/*" disabled={{this.busy}} {{on "change" this.upload}} />
        </label>
        <label>📷 Chụp ảnh phần thưởng
          <input type="file" accept="image/*" capture="environment" disabled={{this.busy}} {{on "change" this.upload}} />
        </label>
        {{#if @award.prize_photo}}<button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.remove}}>Gỡ ảnh</button>{{/if}}
        {{#if this.busy}}<small role="status">Đang xử lý ảnh…</small>{{/if}}
        {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
      </div></details>
    {{/if}}
  </template>
}
