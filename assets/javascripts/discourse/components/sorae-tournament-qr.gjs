import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { createTournamentQR } from "../lib/sorae-qr";

export default class TournamentQR extends Component {
  @tracked opened = false;
  cachedUrl = "";
  cachedCode = null;
  get label() { return this.args.label || "giải đấu"; }
  get buttonLabel() { return this.opened ? "Đóng mã QR" : "Mã QR " + this.label; }
  get visible() { return this.args.always || this.opened; }
  get url() {
    const url = new URL(this.args.path || "/giai-dau",window.location.origin);
    if (!this.args.path && this.args.id) { url.searchParams.set("id",this.args.id); }
    return url.href;
  }
  get code() {
    if (this.cachedUrl !== this.url) {
      this.cachedCode=createTournamentQR(this.url);
      this.cachedUrl=this.url;
    }
    return this.cachedCode;
  }
  get viewBox() { return `0 0 ${this.code.size} ${this.code.size}`; }
  @action toggle(e) { if(this.opened){this.close();return;}this.trigger=e?.currentTarget;this.opened=true;requestAnimationFrame(()=>document.querySelector(".sorae-qr-modal .sl-btn")?.focus()); }
  close(){this.opened=false;requestAnimationFrame(()=>this.trigger?.focus());}
  @action keydown(e){if(e.key==="Escape"){e.preventDefault();this.close();}else if(e.key==="Tab" && this.args.compact){const list=[...e.currentTarget.querySelectorAll("button,a[href]")];if(e.shiftKey && document.activeElement===list[0]){e.preventDefault();list.at(-1)?.focus();}else if(!e.shiftKey && document.activeElement===list.at(-1)){e.preventDefault();list[0]?.focus();}}}
  @action download() {
    const code=this.code, scale=Math.max(4, Math.floor(800/code.size));
    const canvas=document.createElement("canvas");
    canvas.width=canvas.height=code.size*scale;
    const ctx=canvas.getContext("2d");
    ctx.fillStyle="#fff"; ctx.fillRect(0,0,canvas.width,canvas.height);
    ctx.fillStyle="#000";
    for (const [x,y] of code.cells) { ctx.fillRect(x*scale,y*scale,scale,scale); }
    const link=document.createElement("a");
    link.href=canvas.toDataURL("image/png");
    link.download="sorae-giai-dau-qr.png";
    link.click();
  }
  <template>
    {{#unless @always}}<button class={{if @compact "sl-btn sl-icon-btn" (if @live "sl-btn" "btn")}} type="button" aria-label={{this.buttonLabel}} title={{this.buttonLabel}} aria-expanded={{this.opened}} {{on "click" this.toggle}}>{{if @compact "▦ QR" this.buttonLabel}}</button>{{/unless}}
    {{#if this.visible}}
      <div class={{if @compact "sorae-qr-overlay" ""}} {{on "keydown" this.keydown}}>
      <div class={{if @compact "sorae-qr-card sorae-qr-modal" "sorae-qr-card"}} role={{if @compact "dialog" "group"}} aria-label="Mã QR giải đấu" aria-modal={{if @compact "true" "false"}}>
        {{#if @compact}}<button type="button" class="sl-btn" {{on "click" this.toggle}}>✕ Đóng</button>{{/if}}
        <strong>Quét mã để xem {{this.label}}</strong>
        <svg class="sorae-qr-image" xmlns="http://www.w3.org/2000/svg" viewBox={{this.viewBox}} shape-rendering="crispEdges" role="img" aria-label="Mã QR đường dẫn công khai của giải">
          <rect width={{this.code.size}} height={{this.code.size}} fill="#fff"/>
          <path d={{this.code.path}} fill="#000"/>
        </svg>
        <a href={{this.url}}>Mở trang {{this.label}}</a>
        {{#unless @always}}<button class={{if @live "sl-btn" "btn"}} type="button" {{on "click" this.download}}>Tải mã QR (PNG)</button>{{/unless}}
      </div>
      </div>
    {{/if}}
  </template>
}
