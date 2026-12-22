import { draftForm, scopeFor, clearDraft, visibleEditor } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";
import TournamentForm from "./sorae-giai-dau-form";
import LiveBoard from "./sorae-live-board";
import TournamentMedia from "./sorae-tournament-media";
import ShareTournament from "./sorae-share-tournament";
import RulesContent from "./sorae-rules-content";
import TournamentQR from "./sorae-tournament-qr";
import Privacy from "./sorae-privacy";
import ChangeLog from "./sorae-change-log";

const VND = new Intl.NumberFormat("vi-VN", { style: "currency", currency: "VND" });

export default class TournamentBoard extends Component {
  get draftScope(){return scopeFor(this,this.item?.id);}
  @tracked creating = false;
  @tracked editing = false;
  @tracked busy = false;
  @tracked error = "";
  @tracked editSnapshot = null;
  @tracked copying = false;

  get item() {
    const original = this.args.model.item;
    const t = original && this.editSnapshot?.id === original.id ? this.editSnapshot : original;
    if (!t) {
      return null;
    }
    const own = t.own_registration;
    return {
      ...t,
      fee_label: t.display?.location === false ? "" : t.fee_text || (t.fee_vnd ? VND.format(t.fee_vnd) : "Miễn phí"),
      is_live: t.mode === "live",
      can_register: t.logged_in && t.registration_open && (!own || own.status === "withdrawn"),
      can_withdraw: t.status === "open" && own && ["pending", "approved"].includes(own.status),
      is_open: t.status === "open",
      can_draw: t.status === "closed" && !t.drawn,
      can_start: t.status === "closed" && t.drawn,
      is_running: t.status === "running",
      is_finished: t.status === "finished",
      can_cancel: ["open", "closed"].includes(t.status),
      registrations: (t.registrations || []).map((r) => ({
        ...r,
        can_decide: t.status === "open" && r.status === "pending",
        can_score: ["running","finished"].includes(t.status) && r.status === "approved",
        needs_reason: t.status === "finished" || r.weight_grams != null,
        has_final_score: t.status === "finished" && r.status === "approved",
      })),
    };
  }

  get items() {
    return (this.args.model.items || []).map((t) => ({
      ...t,
      link: t.public_path || `/giai-dau?id=${t.id}`,
      fee_label: t.display?.location === false ? "" : t.fee_text || (t.fee_vnd ? VND.format(t.fee_vnd) : "Miễn phí"),
      fill: Math.round((t.approved_count / t.capacity) * 100),
    }));
  }

  get pondLink() { return this.args.model.pond ? "/giai-dau?pond=" + encodeURIComponent(this.args.model.pond) : "/giai-dau"; }
  get todayLink() {
    const parts = Object.fromEntries(new Intl.DateTimeFormat("en-GB",{timeZone:"Asia/Ho_Chi_Minh",year:"numeric",month:"2-digit",day:"2-digit"}).formatToParts(new Date()).map(p => [p.type,p.value]));
    const date = `${parts.year}-${parts.month}-${parts.day}`;
    return this.pondLink + (this.args.model.pond ? "&" : "?") + "day=" + date;
  }
  get previousPage() {
    const page = this.args.model.page;
    return page > 1 ? `/giai-dau?page=${page - 1}${this.args.model.trash ? "&trash=true" : ""}${this.args.model.pond ? "&pond=" + encodeURIComponent(this.args.model.pond) : ""}${this.args.model.kind ? "&kind=" + encodeURIComponent(this.args.model.kind) : ""}${this.args.model.day ? "&day=" + encodeURIComponent(this.args.model.day) : ""}` : null;
  }

  get nextPage() {
    return this.args.model.has_more ? `/giai-dau?page=${this.args.model.page + 1}${this.args.model.trash ? "&trash=true" : ""}${this.args.model.pond ? "&pond=" + encodeURIComponent(this.args.model.pond) : ""}${this.args.model.kind ? "&kind=" + encodeURIComponent(this.args.model.kind) : ""}${this.args.model.day ? "&day=" + encodeURIComponent(this.args.model.day) : ""}` : null;
  }

  @action toggleCopy() { this.copying = !this.copying; this.error = ""; }
  @action copyTournament(event) {
    event.preventDefault();
    const form=event.currentTarget;
    const data = Object.fromEntries(new FormData(form));
    if (!window.confirm("Công bố giải mới từ mẫu giải này? Không sao chép người tham gia, ô hay kết quả.")) { return; }
    this.execute(`/giai-dau/${this.item.id}/copy.json`, data, "POST", (result) => {clearDraft(form);window.location.assign(result.public_path);});
  }

  @action openCreate() {
    this.creating = true;
    this.error = "";
  }

  @action async reloadMedia() { if(!this.item?.id)return; const access=new URLSearchParams(window.location.search).get("access"); const data=await ajax(`/giai-dau/${this.item.id}.json`,{data:access?{access}:{}});if(!visibleEditor(document.querySelector(".sorae-giai-dau"),true))this.editSnapshot=data; }
  @action openEdit() {
    if (this.busy || !this.item?.id) { return; }
    // The LIVE child polls independently. Always fetch the current status and
    // allowed edits before opening the parent form, even after a just-started LIVE.
    const id = this.item.id;
    return this.execute(`/giai-dau/${id}.json`, {}, "GET", (data) => {
      if (!data.can_edit) {
        this.error = "Bạn không còn quyền chỉnh sửa giải này.";
        return;
      }
      this.editSnapshot = data;
      this.editing = true;
    });
  }

  @action deleteTournament(id, title) {
    if (this.busy || !window.confirm(`Xóa giải “${title}” khỏi Sorae.vn? Giải và kết quả sẽ không còn hiển thị công khai. Bạn hoặc quản trị viên có thể khôi phục từ thùng rác.`)) { return; }
    return this.execute(`/giai-dau/${id}.json`, { confirm: "true" }, "DELETE", () => {
      if (this.item) {
        window.location.assign("/giai-dau");
      } else {
        window.location.reload();
      }
    });
  }

  @action restoreTournament(id, title) {
    if (this.busy || !window.confirm(`Khôi phục giải “${title}” và hiển thị lại công khai?`)) { return; }
    return this.execute(`/giai-dau/${id}/restore.json`, {}, "POST", () => window.location.reload());
  }

  @action cancelForm() {
    this.creating = false;
    this.editing = false;
    this.error = "";
  }

  async execute(url, data, method = "POST", onSuccess = () => this.reloadMedia()) {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.error = "";
    try {
      const access = new URLSearchParams(window.location.search).get("access");
      const response = await ajax(url, { type: method, data: {...data, ...(access ? {access} : {})} });
      await onSuccess(response);
    } catch (error) {
      const details = error?.jqXHR?.responseJSON || error?.responseJSON;
      this.error = details?.errors?.join(". ") || "Không thực hiện được thao tác. Vui lòng thử lại hoặc kiểm tra quyền quản lý.";
    } finally {
      this.busy = false;
    }
  }

  @action save(event) {
    event.preventDefault();
    const form=event.currentTarget;
    const tournament = Object.fromEntries(new FormData(form));
    if (tournament.mode === "live") {
      tournament.one_award_per_seat = tournament.one_award_per_seat || "false";
      tournament.photo_required = tournament.photo_required || "false";
    }
    if (this.editing) {
      const suffix = this.item.can_edit_full ? "" : "/info";
      this.execute(`/giai-dau/${this.item.id}${suffix}.json`, { tournament }, "PUT", async()=>{clearDraft(form);try{await this.reloadMedia();}finally{this.editing=false;}});
    } else {
      this.execute("/giai-dau/create.json", { tournament }, "POST", (data) => {
        clearDraft(form); window.location.assign(data.public_path || `/giai-dau?id=${data.id}`);
      });
    }
  }

  @action register() {
    this.execute(`/giai-dau/${this.item.id}/register.json`, {});
  }

  @action withdraw() {
    if (window.confirm("Bạn muốn hủy đăng ký giải đấu?")) {
      this.execute(`/giai-dau/${this.item.id}/withdraw.json`, {});
    }
  }

  @action decide(registrationId, decision) {
    this.execute(`/giai-dau/${this.item.id}/registrations/${registrationId}/decision.json`, { decision });
  }

  @action transition(target) {
    const messages = {
      closed: "Chốt danh sách? Các đăng ký còn chờ duyệt sẽ bị từ chối. Không thể mở lại trong bản này.",
      running: "Bắt đầu thi đấu?",
      finished: "Công bố bảng xếp hạng? Có thể đính chính sau khi kết thúc.",
      reopened: "Mở lại giải đã kết thúc và chuyển về trạng thái đang thi đấu?",
      cancelled: "Hủy giải đấu? Thao tác này không thể hoàn tác.",
    };
    if (window.confirm(messages[target])) {
      const reason = target === "reopened" ? window.prompt("Lý do mở lại giải (3–200 ký tự):") : null;
      if (target === "reopened" && (reason === null || reason.trim().length < 3)) { return; }
      this.execute(`/giai-dau/${this.item.id}/transition.json`, { target, reason });
    }
  }

  @action draw() {
    if (window.confirm("Bốc thăm ngẫu nhiên số ghế từ 1 đến số lượng cần thủ được duyệt? Chỉ thực hiện một lần.")) {
      this.execute(`/giai-dau/${this.item.id}/draw.json`, {});
    }
  }

  @action score(registrationId, event) {
    event.preventDefault();
    const form=event.currentTarget;
    const data=Object.fromEntries(new FormData(form));
    this.execute(`/giai-dau/${this.item.id}/registrations/${registrationId}/result.json`, data,"POST",async()=>{clearDraft(form);await this.reloadMedia();});
  }

  <template>
    <section class="sorae-giai-dau">
      <div class="sorae-top">
        <a href="/giai-dau" class="sorae-kicker">Giải đấu câu cá</a>
        <div class="sorae-actions">
          {{#if this.item}}
            {{#unless @model.tv}}
              {{#unless this.editing}}
                {{#if this.item.can_delete}}
                  <button type="button" class="btn" disabled={{this.busy}} {{on "click" this.toggleCopy}}>Sao chép giải đấu</button>
                  <button type="button" class="btn btn-danger" disabled={{this.busy}} {{on "click" (fn this.deleteTournament this.item.id this.item.title)}}>Xóa giải đấu</button>
                {{/if}}
              {{/unless}}
            {{/unless}}
          {{else}}
            {{#unless this.creating}}
              {{#if @model.can_manage_trash}}
                {{#if @model.trash}}<a class="btn" href="/giai-dau">Danh sách giải</a>{{else}}<a class="btn" href="/giai-dau?trash=true">Thùng rác</a>{{/if}}
              {{/if}}
              {{#if @model.can_create}}
                <button type="button" class="btn btn-primary" {{on "click" this.openCreate}}>+ Tạo giải đấu</button>
              {{/if}}
            {{/unless}}
          {{/if}}
        </div>
      </div>

      {{#if this.error}}
        <div class="sorae-error" role="alert">{{this.error}}</div>
      {{/if}}

      {{#unless this.item.is_live}}{{#if this.item.can_manage}}{{#unless @model.tv}}{{#unless this.editing}}<Privacy @item={{this.item}} @onRefresh={{this.reloadMedia}} />{{/unless}}{{/unless}}{{/if}}{{/unless}}
      {{#if this.copying}}
        <form class="sorae-form" {{draftForm this.draftScope "copy" true}} {{on "submit" this.copyTournament}}>
          <h2>Sao chép giải đấu</h2>
          <p>Giữ điều lệ, logo, giá ca, ảnh phần thưởng và thể thức. Giải mới không có đăng ký, ô nhận, cân cá hay ảnh trao giải.</p>
          <label>Tên giải mới<input name="title" required maxlength="140" value={{this.item.title}} /></label>
          <div class="sorae-form-grid">
            <label>Bắt đầu (giờ Việt Nam)<input type="datetime-local" name="starts_at" required /></label>
            <label>Kết thúc (giờ Việt Nam)<input type="datetime-local" name="ends_at" required /></label>
          </div>
          <div class="sorae-actions"><button class="btn btn-primary" type="submit" disabled={{this.busy}}>Tạo giải từ mẫu</button><button class="btn" type="button" {{on "click" this.toggleCopy}}>Bỏ qua</button></div>
        </form>
      {{/if}}
      {{#if this.creating}}
        <TournamentForm @onSave={{this.save}} @onCancel={{this.cancelForm}} @busy={{this.busy}} />
      {{else if this.editing}}
        <TournamentForm @item={{this.item}} @onSave={{this.save}} @onCancel={{this.cancelForm}} @busy={{this.busy}} />
      {{else if this.item.is_live}}
        <LiveBoard @item={{this.item}} @tv={{@model.tv}} @onEdit={{this.openEdit}} />
      {{else if this.item}}
        <div class="sorae-hero">
          <div class="sorae-status" data-status={{this.item.status}}>{{this.item.status_label}}</div>
          <div class="sorae-brand-row">
            {{#if this.item.pond_logo.url}}<img src={{this.item.pond_logo.url}} alt="Logo hồ câu" />{{/if}}
            {{#if this.item.event_logo.url}}<img src={{this.item.event_logo.url}} alt="Logo giải câu" />{{/if}}
            <div><h1>{{this.item.title}}</h1>
              <p class="sorae-location">{{#if this.item.pond_path}}<a href={{this.item.pond_path}}>{{this.item.pond_name}}</a>{{else}}{{this.item.pond_name}}{{/if}} · {{this.item.address}}</p>
              {{#if this.item.share_path}}<ShareTournament @id={{this.item.id}} @path={{this.item.share_path}} @title={{this.item.title}} />{{/if}}
            </div>
          </div>
          <div class="sorae-hero-grid">
            {{#if this.item.display.schedule}}<div><span>Thời gian bắt đầu</span><strong>{{this.item.starts_label}}</strong></div>{{/if}}
            {{#if this.item.display.schedule}}<div><span>Kết thúc</span><strong>{{this.item.ends_label}}</strong></div>{{/if}}
            {{#if this.item.display.location}}<div><span>Hình thức</span><strong>{{this.item.fishing_type}}</strong></div>{{/if}}
            {{#if this.item.display.location}}<div><span>Lệ phí</span><strong class="sorae-fee-text">{{this.item.fee_label}}</strong></div>{{/if}}
            {{#if this.item.display.booked}}<div><span>Đã xác nhận</span><strong>{{this.item.approved_count}} / {{this.item.capacity}} cần thủ</strong></div>{{/if}}
            {{#if this.item.display.identity}}<div><span>Chủ giải</span><strong>@{{this.item.owner}}</strong></div>{{/if}}
          </div>
          <div class="sorae-actions">
            {{#if this.item.can_register}}
              <button class="btn btn-primary" type="button" disabled={{this.busy}} {{on "click" this.register}}>Đăng ký tham gia</button>
            {{/if}}
            {{#if this.item.own_registration}}
              <span class="sorae-own">Đăng ký của bạn: {{this.item.own_registration.status_label}}</span>
            {{/if}}
            {{#if this.item.can_withdraw}}
              <button class="btn" type="button" disabled={{this.busy}} {{on "click" this.withdraw}}>Hủy đăng ký</button>
            {{/if}}
            {{#unless this.item.logged_in}}
              {{#if this.item.registration_open}}
                <a class="btn btn-primary" href="/login">Đăng nhập để tham gia</a>
              {{/if}}
            {{/unless}}
          </div>
        </div>
        <div class="sorae-detail-grid">
          {{#if this.item.display.rules}}<article class="sorae-panel"><h2>Điều lệ thi đấu</h2><RulesContent @plain={{this.item.rules}} @blocks={{this.item.rules_blocks}} @html={{this.item.rules_html}} /></article>{{/if}}
          {{#if this.item.display.awards}}<article class="sorae-panel"><h2>Giải thưởng</h2><p class="sorae-pre">{{if this.item.prizes this.item.prizes "Chủ giải chưa công bố."}}</p></article>{{/if}}
        </div>

        {{#if this.item.can_manage}}
          <article class="sorae-panel sorae-manage">
            <h2>Quản lý giải đấu</h2>
            <div class="sorae-actions">
              {{#if this.item.can_edit}}<button class="btn" type="button" {{on "click" this.openEdit}}>Chỉnh sửa</button>{{/if}}
              {{#if this.item.is_open}}<button class="btn btn-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.transition "closed")}}>Chốt danh sách</button>{{/if}}
              {{#if this.item.can_draw}}<button class="btn btn-primary" type="button" disabled={{this.busy}} {{on "click" this.draw}}>Bốc thăm vị trí</button>{{/if}}
              {{#if this.item.can_start}}<button class="btn btn-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.transition "running")}}>Bắt đầu thi đấu</button>{{/if}}
              {{#if this.item.is_running}}<button class="btn btn-primary" type="button" disabled={{this.busy}} {{on "click" (fn this.transition "finished")}}>Công bố kết quả</button>{{/if}}
              {{#if this.item.is_finished}}<button class="btn" type="button" disabled={{this.busy}} {{on "click" (fn this.transition "reopened")}}>Mở lại giải</button>{{/if}}
              {{#if this.item.can_cancel}}<button class="btn btn-danger" type="button" disabled={{this.busy}} {{on "click" (fn this.transition "cancelled")}}>Hủy giải</button>{{/if}}
            </div>
            {{#if this.item.is_open}}
              <p class="sorae-note">Duyệt cần thủ sau khi kiểm tra thông tin/lệ phí thủ công. Chốt danh sách sẽ từ chối toàn bộ đăng ký chưa duyệt.</p>
            {{/if}}
            {{#if this.item.is_running}}
              <p class="sorae-note">Nhập kết quả theo gram và số cá cho từng người. Không có cá nhập 0 và 0. Phải lưu tất cả trước khi công bố.</p>
            {{/if}}
            <div class="sorae-table-scroll">
              <table class="sorae-table">
                <thead><tr><th>Cần thủ</th><th>Đăng ký</th><th>Vị trí</th><th>Thao tác / Kết quả</th></tr></thead>
                <tbody>
                  {{#each this.item.registrations as |r|}}
                    <tr>
                      <td>@{{r.username}}</td><td>{{r.status_label}}</td><td>{{r.seat}}</td>
                      <td>
                        {{#if r.can_decide}}
                          <div class="sorae-actions">
                            <button class="btn btn-primary" disabled={{this.busy}} type="button" {{on "click" (fn this.decide r.id "approved")}}>Duyệt</button>
                            <button class="btn" disabled={{this.busy}} type="button" {{on "click" (fn this.decide r.id "rejected")}}>Từ chối</button>
                          </div>
                        {{else if r.can_score}}
                          <form class="sorae-score-form" {{draftForm this.draftScope r.id}} {{on "submit" (fn this.score r.id)}}>
                            <label>Gram<input name="weight_grams" type="number" required min="0" max="1000000" step="1" value={{r.weight_grams}} /></label>
                            <label>Số cá<input name="fish_count" type="number" required min="0" max="100000" step="1" value={{r.fish_count}} /></label>
                            {{#if r.needs_reason}}<label>Lý do chỉnh sửa<input name="reason" required minlength="3" maxlength="200" /></label>{{/if}}
                            <button class="btn btn-primary" type="submit" disabled={{this.busy}}>Lưu</button>
                          </form>
                        {{else}}
                          {{#if r.has_final_score}}{{r.weight_grams}} g · {{r.fish_count}} cá{{/if}}
                        {{/if}}
                      </td>
                    </tr>
                  {{else}}
                    <tr><td colspan="4">Chưa có ai đăng ký.</td></tr>
                  {{/each}}
                </tbody>
              </table>
            </div>
          </article>
        {{/if}}

        {{#if this.item.can_manage}}<ChangeLog @entries={{this.item.change_logs}} />{{/if}}
        <TournamentMedia @data={{this.item}} @manage={{this.item.can_manage}} @onRefresh={{this.reloadMedia}} />
        {{#if this.item.display.seats}}{{#if this.item.drawn}}
          <article class="sorae-panel">
            <h2>Vị trí câu đã bốc thăm</h2>
            <div class="sorae-seat-grid">
              {{#each this.item.participants as |p|}}
                <div class="sorae-seat"><strong>{{p.seat}}</strong><span>@{{p.username}}</span></div>
              {{/each}}
            </div>
          </article>
        {{/if}}
        {{/if}}{{#if this.item.display.ranking}}{{#if this.item.is_finished}}
          <article class="sorae-panel sorae-results">
            <h2>Bảng xếp hạng chung cuộc</h2>
            <p class="sorae-note">Xếp theo tổng trọng lượng, tiếp đến số cá. Bằng cả hai thì đồng hạng.</p>
            <div class="sorae-table-scroll">
              <table class="sorae-table">
                <thead><tr><th>Hạng</th><th>Cần thủ</th><th>Vị trí</th><th>Trọng lượng (g)</th><th>Số cá</th></tr></thead>
                <tbody>
                  {{#each this.item.results as |r|}}
                    <tr><td><strong>{{r.rank}}</strong></td><td>@{{r.username}}</td><td>{{r.seat}}</td><td>{{r.weight_grams}}</td><td>{{r.fish_count}}</td></tr>
                  {{/each}}
                </tbody>
              </table>
            </div>
          </article>
        {{/if}}
        {{/if}}
      {{else}}
        <div class="sorae-list-header">
          {{#if @model.trash}}
            <h1>Giải đấu đã xóa</h1><p>Chủ hồ xem giải đã xóa của mình; quản trị viên xem được tất cả. Khôi phục để hiển thị lại giải và toàn bộ dữ liệu.</p>
          {{else}}
            <h1>Sorae Trực Tiếp</h1><p>Theo dõi giải đấu, sự kiện và hoạt động hồ câu.</p>
            <nav class="sorae-actions"><a href="/giai-dau">Tất cả</a><a href="/giai-dau?kind=tournament">Giải đấu</a><a href="/giai-dau?kind=event">Sự kiện</a><a href="/giai-dau?kind=daily">Hồ theo ngày</a></nav>
            {{#if @model.pond_name}}<h2>{{@model.pond_name}}</h2><p>{{@model.pond_address}}</p>
              <div class="sorae-actions"><a class="btn" href={{this.todayLink}}>Hôm nay</a><a class="btn" href={{this.pondLink}}>Tất cả ngày</a><TournamentQR @path={{this.pondLink}} @label="hồ câu" /></div>
            {{else}}<a href={{this.todayLink}}>Chương trình hôm nay</a>{{/if}}
          {{/if}}
        </div>
        <div class="sorae-list">
          {{#each this.items as |t|}}
            <article class="sorae-card">
              <div class="sorae-card-top"><span class="sorae-status" data-status={{t.status}}>{{t.status_label}}</span><span class="sorae-muted">{{t.fishing_type}}</span></div>
              <h2>{{#if @model.trash}}{{t.title}}{{else}}<a href={{t.link}}>{{t.title}}</a>{{/if}}</h2>
              <p class="sorae-location">{{#if t.pond_path}}<a href={{t.pond_path}}>{{t.pond_name}}</a>{{else}}{{t.pond_name}}{{/if}} · {{t.address}}</p>
              <p>{{t.starts_label}}</p>
              <div class="sorae-card-bottom"><strong class="sorae-fee-text">{{t.fee_label}}</strong>{{#if t.display.booked}}<span>{{t.approved_count}} đã đặt{{#if t.display.capacity}} / {{t.capacity}}{{/if}}</span>{{/if}}</div>
              {{#if t.display.booked}}{{#if t.display.capacity}}<progress value={{t.approved_count}} max={{t.capacity}} aria-label="Số cần thủ đã xác nhận"></progress>{{/if}}{{/if}}
              {{#if @model.trash}}
                <p class="sorae-muted">Đã xóa: {{t.deleted_label}}</p>
                <button type="button" class="btn" disabled={{this.busy}} {{on "click" (fn this.restoreTournament t.id t.title)}}>Khôi phục</button>
              {{else}}
                <div class="sorae-actions sorae-card-bottom">
                  <a class="sorae-card-link" href={{t.link}}>Xem giải đấu →</a>
                  {{#if t.can_delete}}<button type="button" class="btn btn-danger" disabled={{this.busy}} {{on "click" (fn this.deleteTournament t.id t.title)}}>Xóa giải</button>{{/if}}
                </div>
              {{/if}}
            </article>
          {{else}}
            <div class="sorae-empty">
              {{#if @model.trash}}<h2>Thùng rác trống</h2>{{else}}<h2>Chưa có giải đấu</h2><p>Giải đấu sẽ xuất hiện tại đây sau khi chủ hồ công bố.</p>{{/if}}
            </div>
          {{/each}}
        </div>
        <nav class="sorae-pagination" aria-label="Phân trang">
          {{#if this.previousPage}}<a class="btn" href={{this.previousPage}}>Trang trước</a>{{/if}}
          {{#if this.nextPage}}<a class="btn" href={{this.nextPage}}>Trang sau</a>{{/if}}
        </nav>
      {{/if}}
    </section>
  </template>
}
