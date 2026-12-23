import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import DEditor from "discourse/components/d-editor";
import { compressPhoto } from "../lib/sorae-photo";
import { uploadWeighing } from "../lib/sorae-upload-progress";

// DEditor callbacks vary across Discourse versions; never stringify an object.
export function editorText(value) {
  if (typeof value === "string") return value;
  for (const candidate of [value?.raw, value?.markdown, value?.target?.value, value?.value]) {
    if (typeof candidate === "string") return candidate;
  }
  return null;
}

export default class SoraeNativeEditor extends Component {
  @tracked busy = false;
  @tracked error = "";
  @tracked progress = "";
  @tracked sourceMode = false;
  editorTouched = false;
  @action editorIntent(){this.editorTouched=true;}
  @action toggleSource(){this.editorTouched=false;this.sourceMode=!this.sourceMode;}
  @action changeSource(e){this.args.onChange(e.target.value);}
  @action change(value) {
    const raw = editorText(value);
    const original=this.args.value||"";
    // Rich-text initialization can serialize Markdown without paragraph breaks.
    // Never replace the authoritative raw value with a whitespace-only rewrite.
    if(!this.editorTouched || raw===null || raw===original || (original.includes("\n") && raw.replace(/\s+/g,"")===original.replace(/\s+/g,"") && raw.split("\n").length<original.split("\n").length))return;
    this.args.onChange(raw);
  }
  @action choose(e) {
    const files = Array.from(e.target.files || []);
    e.target.value = "";
    this.addImages(files);
  }
  @action drag(e) {
    if (Array.from(e.dataTransfer?.types || []).includes("Files")) e.preventDefault();
  }
  @action drop(e) {
    const files = Array.from(e.dataTransfer?.files || []).filter(f => f.type.startsWith("image/"));
    if (files.length) { e.preventDefault(); e.stopPropagation(); e.currentTarget.closest("form")?.dispatchEvent(new Event("input",{bubbles:true})); this.addImages(files); }
  }
  @action paste(e) {
    const files = Array.from(e.clipboardData?.files || []).filter(f => f.type.startsWith("image/"));
    if (files.length) { e.preventDefault(); e.stopPropagation(); e.currentTarget.closest("form")?.dispatchEvent(new Event("input",{bubbles:true})); this.addImages(files); }
  }
  async addImages(files) {
    if (!files.length || this.busy || this.args.disabled) return;
    if (files.length > 4) { this.error = "Chọn tối đa 4 ảnh mỗi lần."; return; }
    this.busy = true; this.error = ""; this.args.onBusy?.(true);
    try {
      for (const [i,file] of files.entries()) {
        this.progress = `Ảnh ${i+1}/${files.length}: đang chuẩn bị…`;
        const photo = await compressPhoto(file);
        const result = await uploadWeighing("/giai-dau/editor-image.json", {photo_data:photo.data,...(this.args.eventId?{event_id:this.args.eventId}:{})}, p => {
          if (this.isDestroying || this.isDestroyed) return;
          this.progress = p.stage === "upload" && p.total ? `Đang tải ảnh ${i+1}/${files.length}: ${Math.round(p.loaded/p.total*100)}%` : "Máy chủ đang xử lý ảnh…";
        });
        if (this.isDestroying || this.isDestroyed) return;
        if (typeof result.url !== "string" || !result.url || /[\s<>()]/.test(result.url)) throw new Error("Địa chỉ ảnh không hợp lệ.");
        const raw = (this.args.value || "") + `\n\n![Ảnh](${result.url})\n`;
        if (raw.length > this.args.maxLength) throw new Error("Nội dung đã đạt giới hạn ký tự; ảnh chưa được chèn.");
        this.args.onChange(raw);
      }
      this.progress = "Đã chèn ảnh.";
    } catch(e) { this.error = e.message || "Không tải được ảnh."; this.progress = ""; }
    finally { if (!this.isDestroying && !this.isDestroyed) { this.busy = false; this.args.onBusy?.(false); } }
  }
  <template>
    <section class="sorae-native-rules" {{on "dragover" this.drag}} {{on "drop" this.drop capture=true}} {{on "paste" this.paste capture=true}}>
      <h3>{{@title}}</h3>
      <div class="sorae-native-editor-box">
        <button type="button" class="btn btn-small" {{on "click" this.toggleSource}} disabled={{this.busy}}>{{if this.sourceMode "Soạn thảo Discourse" "Markdown gốc"}}</button>
        {{#if this.sourceMode}}<textarea class="sorae-raw-editor" aria-label={{@title}} rows="9" maxlength={{@maxLength}} value={{@value}} {{on "input" this.changeSource}} disabled={{@disabled}}></textarea>{{else}}<div {{on "beforeinput" this.editorIntent capture=true}} {{on "input" this.editorIntent capture=true}} {{on "click" this.editorIntent capture=true}} {{on "keydown" this.editorIntent capture=true}}><DEditor @value={{@value}} @change={{this.change}} /></div>{{/if}}
        <div class="sorae-native-upload">
          <label class="sorae-editor-image-pick">📎 Tải ảnh lên
            <input type="file" accept="image/*" multiple disabled={{this.busy}} {{on "change" this.choose}} />
          </label>
          <small>Hoặc kéo thả, dán ảnh vào trình soạn thảo.</small>
        </div>
      </div>
      {{#if this.progress}}<p role="status" class="sorae-note">{{this.progress}}</p>{{/if}}
      {{#if this.error}}<p role="alert" class="sorae-error">{{this.error}}</p>{{/if}}
      {{#if @name}}<input type="hidden" name={{@name}} value={{@value}} />{{/if}}
    </section>
  </template>
}
