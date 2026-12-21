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
  @action toggle() { this.opened=!this.opened; }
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
    {{#unless @always}}<button class={{if @live "sl-btn" "btn"}} type="button" {{on "click" this.toggle}}>{{this.buttonLabel}}</button>{{/unless}}
    {{#if this.visible}}
      <div class="sorae-qr-card">
        <strong>Quét mã để xem {{this.label}}</strong>
        <svg class="sorae-qr-image" xmlns="http://www.w3.org/2000/svg" viewBox={{this.viewBox}} shape-rendering="crispEdges" role="img" aria-label="Mã QR đường dẫn công khai của giải">
          <rect width={{this.code.size}} height={{this.code.size}} fill="#fff"/>
          <path d={{this.code.path}} fill="#000"/>
        </svg>
        <a href={{this.url}}>Mở trang {{this.label}}</a>
        {{#unless @always}}<button class={{if @live "sl-btn" "btn"}} type="button" {{on "click" this.download}}>Tải mã QR (PNG)</button>{{/unless}}
      </div>
    {{/if}}
  </template>
}
