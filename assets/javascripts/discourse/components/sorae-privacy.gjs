import { draftForm, scopeFor, clearDraft } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { ajax } from "discourse/lib/ajax";

const labels = {
  identity:"Tên và logo hồ", location:"Địa chỉ, hình thức và giá ca", schedule:"Thời gian chương trình",
  capacity:"Tổng số ô", booked:"Số ô đặt / đang câu và trạng thái chỗ", available:"Số suất còn trống",
  seats:"Sơ đồ ô", names:"Tên cần thủ", sessions:"Giờ vào / hết ca", fish_count:"Số cá và lượt cân",
  total_weight:"Tổng trọng lượng toàn hồ", ranking:"Bảng xếp hạng", history:"Nhật ký cân cá",
  photos:"Ảnh minh chứng cân cá / giải thưởng", awards:"Hạng mục giải thưởng", gifts:"Rung và quà",
  gift_stock:"Số lượng quà", gift_history:"Nhật ký nhận quà", rules:"Điều lệ",
};
export default class SoraePrivacy extends Component {
  get draftScope(){return scopeFor(this,this.args.item.id);}
  @tracked mode = this.args.item.visibility_mode || "public";
  @tracked flags = {...this.args.item.visibility_fields};
  @tracked busy = false;
  @tracked error = "";
  @tracked saved=false;
  @tracked rotate = false;
  get fields() { return Object.entries(labels).map(([key,label])=>({key,label,checked: this.flags[key]})); }
  get isPublic() { return this.mode === "public"; }
  get isPrivate() { return this.mode === "private"; }
  get isLink() { return this.mode === "link"; }
  @action modeChange(e) { this.saved=false;this.mode = e.target.value; }
  @action toggle(e) { this.saved=false;this.flags = {...this.flags,[e.target.name]:e.target.checked}; }
  @action rotateChange(e) { this.rotate = e.target.checked; }
  @action allOff() { this.flags = Object.fromEntries(Object.keys(labels).map(k=>[k,false])); }
  @action reset() { const kind=this.args.item.program_kind; this.flags = Object.fromEntries(Object.keys(labels).map(k=>[k,!["names","sessions"].includes(k) && !(kind!=="tournament" && ["booked","seats","ranking","awards"].includes(k)) && !(kind==="daily" && ["available","total_weight"].includes(k))])); }
  @action restoreDraft(e){ const f=e.detail; if(f.visibility_mode) this.mode=f.visibility_mode; this.flags=Object.fromEntries(Object.keys(labels).map(k=>[k,typeof f[k]==="boolean"?f[k]:this.flags[k]])); this.rotate=false; }
  @action async save(e) {
    e.preventDefault();
    if (this.busy) { return; }
    const form=e.currentTarget;
    this.saved=false; this.busy = true; this.error = "";
    try {
      await ajax(`/giai-dau/${this.args.item.id}/privacy.json`,{type:"POST",data:{mode:this.mode,fields:JSON.stringify(this.flags),rotate:this.rotate?"true":"false"}});
      clearDraft(form); this.rotate=false; await this.args.onRefresh?.();this.saved=true;
    } catch(err) { this.error=err?.jqXHR?.responseJSON?.errors?.join(" ") || "Không lưu được quyền hiển thị."; }
    finally { this.busy=false; }
  }
  <template>
    <details class="sorae-panel sorae-privacy">
      <summary>Quyền riêng tư &amp; hiển thị công khai · {{if this.isPrivate "Riêng tư" (if this.isLink "Có liên kết" "Công khai")}}</summary>
      <form {{draftForm this.draftScope "privacy" true}} {{on "sorae-restore" this.restoreDraft}} {{on "submit" this.save}}>
        <label>Ai có thể xem?
          <select name="visibility_mode" value={{this.mode}} {{on "change" this.modeChange}}>
            <option value="public" selected={{this.isPublic}}>Công khai</option>
            <option value="link" selected={{this.isLink}}>Chỉ người có đường dẫn riêng</option>
            <option value="private" selected={{this.isPrivate}}>Chỉ người quản lý</option>
          </select>
        </label>
        {{#if this.isLink}}
          <label><input type="checkbox" name="rotate" data-no-draft="true" checked={{this.rotate}} {{on "change" this.rotateChange}} /> Đổi mã chia sẻ (thu hồi đường dẫn cũ)</label>
          <p>Đường dẫn riêng có thể được người nhận chuyển tiếp. Sau khi lưu, dùng nút Chia sẻ để gửi đường dẫn mới.</p>
        {{/if}}
        <div class="sorae-privacy-grid">
          {{#each this.fields key="key" as |f|}}
            <label><input type="checkbox" name={{f.key}} checked={{f.checked}} {{on "change" this.toggle}} /> {{f.label}}</label>
          {{/each}}
        </div>
        <p>Ẩn thông tin không xóa dữ liệu. Các mục công khai khác có thể cho phép suy ra số liệu; ảnh đã từng chia sẻ qua CDN không tự bị thu hồi.</p>
        {{#if this.error}}<p role="alert">{{this.error}}</p>{{/if}}
        {{#if this.saved}}<p role="status">Đã lưu quyền hiển thị.</p>{{/if}}<div class="sorae-actions"><button type="button" class="btn" data-draft-change="true" {{on "click" this.allOff}}>Ẩn tất cả</button><button type="button" class="btn" data-draft-change="true" {{on "click" this.reset}}>Mặc định</button><button type="submit" class="btn btn-primary" disabled={{this.busy}}>Lưu quyền hiển thị</button></div>
      </form>
    </details>
  </template>
}
