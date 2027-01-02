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
  @tracked queue=[];
  @tracked uploaded=0;
  @tracked completed=0;
  @tracked kind = "event_logo";
  @tracked data = "";
  @tracked preview = "";
  @tracked error = "";
  @tracked busy = false;
  @tracked success = "";
  @tracked caption = "";
  @tracked selectedPhotoId = null;
  @tracked editingPhotoId = null;
  @tracked editedCaption = "";
  sequence = 0;

  get logos() {
    return [
      {kind:"event_logo",label:"Logo giải đấu",media:this.args.data.event_logo},
      {kind:"pond_logo",label:"Logo hồ câu",media:this.args.data.pond_logo},
    ];
  }
  get photos() { return (this.args.data.award_photos || []).map(m=>({...m,editing:m.id===this.editingPhotoId})); }
  get selectedPhoto() { return this.photos.find(m=>m.id===this.selectedPhotoId); }
  get photoPosition() { return this.photos.findIndex(m=>m.id===this.selectedPhotoId)+1; }
  get prevDisabled() { return this.photoPosition<=1; }
  get nextDisabled() { return this.photoPosition>=this.photos.length; }
  get maxPhotos() { return this.photos.length>=12; }
  get uploadLabel() { return this.isAward ? "Ảnh trao giải" : this.isEventLogo ? "Logo giải đấu" : "Logo hồ câu"; }
  get hasMedia() { return this.photos.length > 0 || this.args.manage; }
  get isAward() { return this.kind === "award_photo"; }
  get isEventLogo() { return this.kind === "event_logo"; }
  get isPondLogo() { return this.kind === "pond_logo"; }
  get pendingPhotos(){return this.queue.filter(x=>x.state!=="saved");}
  get disabled() { return this.busy || (this.isAward ? !this.pendingPhotos.length : !this.data); }
  get uploadButton(){return this.busy?"Đang xử lý "+this.completed+"/"+this.queue.length:this.isAward?"Tải "+this.pendingPhotos.length+" ảnh":"Lưu ảnh";}
  @action removeQueued(key){if(!this.busy)this.queue=this.queue.filter(x=>x.key!==key);}
  updateQueued(key,fields){this.queue=this.queue.map(x=>x.key===key?{...x,...fields}:x);}


  willDestroy() { super.willDestroy(); this.sequence++; }

  @action chooseKind(e) {
    this.changeTarget(e.target.value);
    e.target.value=this.kind;
  }
  @action changeTarget(kind) {
    if(this.busy || this.kind===kind) return;
    if((this.data||this.pendingPhotos.length) && !window.confirm("Đổi loại ảnh? Ảnh chưa lưu sẽ bị bỏ.")) return;
    this.kind = kind;this.queue=[];this.completed=0;
    this.data = "";
    this.preview = "";
    this.caption = "";
    this.error = "";
    this.success = "";
    this.sequence++;
  }
  @action changeCaption(e) { this.caption = e.target.value; }
  @action openPhoto(id,e) {
    const dialog=e.currentTarget.closest(".sorae-media-panel")?.querySelector(".sorae-gallery-viewer");
    const photo=this.photos.find(m=>m.id===id);
    if (!photo) return;
    if (!dialog || typeof dialog.showModal!=="function") { window.open(photo.url,"_blank","noopener,noreferrer"); return; }
    this.selectedPhotoId=id;
    if (!dialog.open) dialog.showModal();
  }
  @action closePhoto(e) { e.currentTarget.closest("dialog")?.close(); }
  @action clearPhoto() { this.selectedPhotoId=null; }
  @action stepPhoto(direction) {
    const next=this.photos[this.photoPosition-1+direction];
    if(next) this.selectedPhotoId=next.id;
  }
  @action viewerKeys(e) {
    if(e.key==="ArrowLeft"){e.preventDefault();this.stepPhoto(-1);}
    if(e.key==="ArrowRight"){e.preventDefault();this.stepPhoto(1);}
  }
  @action editCaption(m) {
    if(this.busy || !this.args.manage) return;
    this.editingPhotoId=m.id; this.editedCaption=m.caption||""; this.error=""; this.success="";
  }
  @action cancelCaption() { this.editingPhotoId=null; this.editedCaption=""; }
  @action changeEditedCaption(e) { this.editedCaption=e.target.value; }
  @action async saveCaption(e) {
    e.preventDefault();
    if(this.busy || !this.args.manage || !this.editingPhotoId) return;
    this.busy=true; this.error=""; this.success="";
    try {
      await ajax("/giai-dau/"+this.args.data.id+"/media/"+this.editingPhotoId+".json",{type:"PATCH",data:{caption:this.editedCaption}});
      this.cancelCaption(); this.success="Đã cập nhật chú thích."; await this.args.onRefresh?.();
    } catch(error) {
      this.error=error?.jqXHR?.responseJSON?.errors?.join(". ")||error?.responseJSON?.errors?.join(". ")||"Không lưu được chú thích.";
    } finally {this.busy=false;}
  }

  @action async selectPhoto(e) {
    const files=Array.from(e.target.files||[]);
    const file = files[0];
    e.target.value = "";
    if (!file || this.busy) { return; }
    if(this.isAward){
      this.queue=this.pendingPhotos;
      const remaining=Math.max(0,12-this.photos.length-this.queue.length);
      const accepted=files.slice(0,remaining);
      this.error=files.length>remaining?"Chỉ còn "+remaining+" chỗ trống trong album.":"";
      this.success="";this.busy=true;
      try{
        for(const f of accepted){
          const key=globalThis.crypto?.randomUUID?.()||("media-"+Date.now()+"-"+Math.random().toString(36).slice(2));
          try{const compressed=await compressPhoto(f,{transparent:false});if(this.isDestroying)return;this.queue=[...this.queue,{key,data:compressed.data,name:f.name,state:"ready",status:"Sẵn sàng"}];}
          catch(e){this.error=(this.error?this.error+" · ":"")+f.name+": "+(e.message||"Không đọc được ảnh");}
        }
      }finally{this.busy=false;}
      return;
    }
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
    if(this.isAward){
      this.busy=true;this.error="";this.success="";this.completed=0;
      const pending=this.pendingPhotos;
      try{
        for(const row of pending){
          this.updateQueued(row.key,{state:"uploading",status:"Đang tải…"});
          try{
            await ajax("/giai-dau/"+this.args.data.id+"/media.json",{type:"POST",data:{kind:"award_photo",photo_data:row.data,caption:this.caption,request_key:row.key}});
            this.updateQueued(row.key,{state:"saved",status:"✓ Đã lưu"});this.completed++;
          }catch(e){this.updateQueued(row.key,{state:"error",status:e?.jqXHR?.responseJSON?.errors?.join(". ")||"Chưa tải được · có thể thử lại"});}
        }
        this.success="Đã lưu "+this.completed+"/"+pending.length+" ảnh.";
        if(this.pendingPhotos.length)this.error="Các ảnh chưa thành công được giữ lại để thử lại.";
        else{clearDraft(form);this.caption="";}
        await this.args.onRefresh?.();
      }finally{this.busy=false;}
      return;
    }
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
          {{#if this.error}}<p class="sorae-media-error" role="alert">{{this.error}}</p>{{/if}}
          {{#if this.success}}<p role="status">{{this.success}}</p>{{/if}}
          <details class="sorae-media-manager">
            <summary>🖼 Logo &amp; thêm ảnh trao giải</summary>
            <div class="sorae-media-logos-list">
              {{#each this.logos as |m|}}
                <div class="sorae-logo-card">
                  {{#if m.media}}<a href={{m.media.url}} target="_blank" rel="noopener noreferrer"><img src={{m.media.url}} alt={{m.label}} /></a>{{else}}<span class="sorae-logo-empty" aria-hidden="true">🖼</span>{{/if}}
                  <div><strong>{{m.label}}</strong><small>{{if m.media "Đã có logo" "Chưa có logo"}}</small>
                    <div class="sorae-media-actions">
                      <button class={{if @live "sl-btn" "btn"}} type="button" disabled={{this.busy}} {{on "click" (fn this.changeTarget m.kind)}}>{{if m.media "Thay logo" "Thêm logo"}}</button>
                      {{#if m.media}}<button class={{if @live "sl-btn" "btn"}} type="button" disabled={{this.busy}} {{on "click" (fn this.remove m.media.id)}}>Gỡ</button>{{/if}}
                    </div>
                  </div>
                </div>
              {{/each}}
            </div>
            <div class="sorae-media-album-action"><strong>📷 Album trao giải · {{this.photos.length}}/12</strong><button type="button" class={{if @live "sl-btn" "btn"}} disabled={{this.busy}} {{on "click" (fn this.changeTarget "award_photo")}}>Thêm ảnh trao giải</button></div>
            <form class="sorae-media-form" {{draftForm this.draftScope "media" true}} {{on "submit" this.add}}>
              <strong class="sorae-media-target">Đang chỉnh: {{this.uploadLabel}}</strong>
              <label>Loại hình ảnh
                <select name="kind" disabled={{this.busy}} {{on "change" this.chooseKind}}>
                  <option value="event_logo" selected={{this.isEventLogo}}>Logo giải câu</option>
                  <option value="pond_logo" selected={{this.isPondLogo}}>Logo hồ câu</option>
                  <option value="award_photo" selected={{this.isAward}}>Ảnh trao giải</option>
                </select>
              </label>
              <label>Chọn ảnh
                <input type="file" accept="image/*" multiple={{this.isAward}} disabled={{this.busy}} {{on "change" this.selectPhoto}} />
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
              {{#if this.isAward}}<div class="sl052-media-queue">{{#each this.queue key="key" as |q|}}<figure data-state={{q.state}}><img src={{q.data}} alt={{q.name}} /><figcaption>{{q.status}}</figcaption><button type="button" class="btn" disabled={{this.busy}} {{on "click" (fn this.removeQueued q.key)}}>×</button></figure>{{/each}}</div>{{/if}}
              <button type="submit" class={{if @live "sl-btn sl-primary" "btn btn-primary"}} disabled={{this.disabled}}>{{this.uploadButton}}</button>
            </form>
            {{#if this.isAward}}{{#if this.maxPhotos}}<p role="status">Album đã đủ 12 ảnh. Gỡ một ảnh trước khi thêm.</p>{{/if}}{{/if}}
            <small>Logo mới thay logo cũ cùng loại. Ảnh và logo hiển thị theo cài đặt quyền riêng tư của giải; có thể cập nhật sau khi giải kết thúc.</small>
          </details>
        {{/if}}
        {{#if this.photos.length}}
          {{#if @tv}}<h2>Hình ảnh trao giải</h2>{{else}}<div class="sorae-media-heading"><h2>📷 Hình ảnh trao giải</h2><small>{{this.photos.length}} ảnh</small></div>{{/if}}
          <div class="sorae-award-gallery">
            {{#each this.photos key="id" as |m|}}
              <figure>
                {{#if @tv}}<a href={{m.url}} target="_blank" rel="noopener noreferrer"><img src={{m.url}} loading="lazy" alt={{if m.caption m.caption "Hình ảnh trao giải"}} /></a>{{else}}<button class="sorae-gallery-thumb" type="button" aria-label="Xem ảnh lớn" {{on "click" (fn this.openPhoto m.id)}}><img src={{m.url}} loading="lazy" alt={{if m.caption m.caption "Hình ảnh trao giải"}} /></button>{{/if}}
                {{#if m.caption}}<figcaption>{{m.caption}}</figcaption>{{/if}}
                {{#if @manage}}
                  {{#if m.editing}}
                    <form class="sorae-caption-form" data-sorae-draft="open" {{on "submit" this.saveCaption}}>
                      <label>Chú thích<input maxlength="200" value={{this.editedCaption}} {{on "input" this.changeEditedCaption}} /></label>
                      <div class="sorae-media-actions"><button type="submit" class={{if @live "sl-btn sl-primary" "btn btn-primary"}} disabled={{this.busy}}>Lưu</button><button class={{if @live "sl-btn" "btn"}} type="button" disabled={{this.busy}} {{on "click" this.cancelCaption}}>Hủy</button></div>
                    </form>
                  {{else}}
                    <div class="sorae-media-actions"><button type="button" class={{if @live "sl-btn" "btn"}} disabled={{this.busy}} {{on "click" (fn this.editCaption m)}}>✎ Chú thích</button><button type="button" class={{if @live "sl-btn" "btn"}} disabled={{this.busy}} {{on "click" (fn this.remove m.id)}}>Gỡ ảnh</button></div>
                  {{/if}}
                {{/if}}
              </figure>
            {{/each}}
          </div>
          {{#unless @tv}}<dialog class="sorae-gallery-viewer" aria-label="Xem ảnh trao giải" {{on "close" this.clearPhoto}} {{on "keydown" this.viewerKeys}}>
            <div class="sorae-viewer-head"><strong aria-live="polite">{{#if this.selectedPhoto}}Ảnh {{this.photoPosition}} / {{this.photos.length}}{{else}}Ảnh trao giải{{/if}}</strong><button type="button" class="btn" {{on "click" this.closePhoto}}>✕ Đóng</button></div>
            {{#if this.selectedPhoto}}
              <img src={{this.selectedPhoto.url}} alt={{if this.selectedPhoto.caption this.selectedPhoto.caption "Hình ảnh trao giải"}} />
              {{#if this.selectedPhoto.caption}}<p>{{this.selectedPhoto.caption}}</p>{{/if}}
              <div class="sorae-viewer-nav"><button type="button" class="btn" disabled={{this.prevDisabled}} {{on "click" (fn this.stepPhoto -1)}}>← Trước</button><a href={{this.selectedPhoto.url}} target="_blank" rel="noopener noreferrer">Ảnh gốc ↗</a><button type="button" class="btn" disabled={{this.nextDisabled}} {{on "click" (fn this.stepPhoto 1)}}>Sau →</button></div>
            {{/if}}
          </dialog>{{/unless}}
        {{/if}}
      </section>
    {{/if}}
  </template>
}
