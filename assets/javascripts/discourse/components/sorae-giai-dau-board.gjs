import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";
import TournamentForm from "./sorae-giai-dau-form";
import LiveBoard from "./sorae-live-board";
import PondForm from "./sorae-pond-form";
import TournamentMedia from "./sorae-tournament-media";
import ShareTournament from "./sorae-share-tournament";
import { compressPhoto } from "../lib/sorae-photo";

const VND = new Intl.NumberFormat("vi-VN", { style: "currency", currency: "VND" });

export default class TournamentBoard extends Component {
  @tracked creating = false;
  @tracked editing = false;
  @tracked busy = false;
  @tracked error = "";
  @tracked creatingPond = false;
  @tracked editingPond = false;
  @tracked logoBusy = false;

  get item() {
    const t = this.args.model.item;
    if (!t) {
      return null;
    }
    const own = t.own_registration;
    return {
      ...t,
      fee_label: t.fee_text || (t.fee_vnd ? VND.format(t.fee_vnd) : "Miễn phí"),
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
        can_score: t.status === "running" && r.status === "approved",
        has_final_score: t.status === "finished" && r.status === "approved",
      })),
    };
  }

  get pond() { return this.args.model.pond; }
  get ponds() { return this.args.model.ponds || []; }
  get myPonds() { return this.args.model.my_ponds || []; }
  get listTitle() { return this.pond ? "Các giải của hồ" : "Các giải gần đây"; }
  get items() {
    return (this.args.model.items || []).map((t) => ({
      ...t,
      link: t.public_path || `/giai-dau?id=${t.id}`,
      fee_label: t.fee_text || (t.fee_vnd ? VND.format(t.fee_vnd) : "Miễn phí"),
      fill: Math.round((t.approved_count / t.capacity) * 100),
    }));
  }

  get previousPage() {
    const page = this.args.model.page;
    return page > 1 ? `${this.pond?.link || "/giai-dau"}?page=${page - 1}` : null;
  }

  get nextPage() {
    return this.args.model.has_more ? `${this.pond?.link || "/giai-dau"}?page=${this.args.model.page + 1}` : null;
  }

  @action openCreate() {
    if (!this.myPonds.length) { this.creatingPond = true; this.error = ""; return; }
    this.creating = true;
    this.error = "";
  }

  @action openCreatePond() { this.creatingPond = true; this.error = ""; }
  @action openEditPond() { this.editingPond = true; this.error = ""; }
  @action savePond(event) {
    event.preventDefault();
    const pond = Object.fromEntries(new FormData(event.currentTarget));
    if (this.editingPond) { this.execute("/giai-dau/ponds/" + this.pond.id + ".json", { pond }, "PUT"); }
    else { this.execute("/giai-dau/ponds.json", { pond }, "POST", (data) => window.location.assign(data.link)); }
  }
  @action async changePondLogo(event) {
    const file = event.target.files?.[0];
    event.target.value = "";
    if (!file || this.logoBusy) { return; }
    this.logoBusy = true;
    this.error = "";
    try {
      const compressed = await compressPhoto(file, { transparent: true });
      await ajax("/giai-dau/ponds/" + this.pond.id + "/logo.json", { type: "POST", data: { photo_data: compressed.data } });
      window.location.reload();
    } catch (error) {
      this.error = error?.jqXHR?.responseJSON?.errors?.join(". ") || error.message || "Không tải được logo.";
    } finally { this.logoBusy = false; }
  }
  @action removePondLogo() {
    if (!window.confirm("Gỡ logo hồ câu?")) { return; }
    this.execute("/giai-dau/ponds/" + this.pond.id + "/logo.json", { remove: "true" });
  }
  @action reloadMedia() { window.location.reload(); }
  @action openEdit() {
    this.editing = true;
    this.error = "";
  }

  @action cancelForm() {
    this.creating = false;
    this.editing = false;
    this.creatingPond = false;
    this.editingPond = false;
    this.error = "";
  }

  async execute(url, data, method = "POST", onSuccess = () => window.location.reload()) {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.error = "";
    try {
      const response = await ajax(url, { type: method, data });
      onSuccess(response);
    } catch (error) {
      const details = error?.jqXHR?.responseJSON || error?.responseJSON;
      this.error = details?.errors?.join(". ") || "Không thực hiện được thao tác. Vui lòng thử lại hoặc kiểm tra quyền quản lý.";
    } finally {
      this.busy = false;
    }
  }

  @action save(event) {
    event.preventDefault();
    const tournament = Object.fromEntries(new FormData(event.currentTarget));
    if (tournament.mode === "live") {
      tournament.one_award_per_seat = tournament.one_award_per_seat || "false";
      tournament.photo_required = tournament.photo_required || "false";
    }
    if (this.editing) {
      const suffix = this.item.can_edit_full ? "" : "/info";
      this.execute(`/giai-dau/${this.item.id}${suffix}.json`, { tournament }, "PUT");
    } else {
      this.execute("/giai-dau/create.json", { tournament }, "POST", (data) => {
        window.location.assign(data.public_path || `/giai-dau?id=${data.id}`);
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
      finished: "Công bố bảng xếp hạng? Kết quả sẽ không còn chỉnh sửa được.",
      cancelled: "Hủy giải đấu? Thao tác này không thể hoàn tác.",
    };
    if (window.confirm(messages[target])) {
      this.execute(`/giai-dau/${this.item.id}/transition.json`, { target });
    }
  }

  @action draw() {
    if (window.confirm("Bốc thăm ngẫu nhiên số ghế từ 1 đến số lượng cần thủ được duyệt? Chỉ thực hiện một lần.")) {
      this.execute(`/giai-dau/${this.item.id}/draw.json`, {});
    }
  }

  @action score(registrationId, event) {
    event.preventDefault();
    const data = Object.fromEntries(new FormData(event.currentTarget));
    this.execute(`/giai-dau/${this.item.id}/registrations/${registrationId}/result.json`, data);
  }

  <template>
    <section class="sorae-giai-dau">
      <div class="sorae-top">
        <a href="/giai-dau" class="sorae-kicker">Giải đấu câu cá</a>
        {{#unless this.item}}
          {{#if @model.can_create}}
            {{#unless this.creating}}
              <button type="button" class="btn" {{on "click" this.openCreatePond}}>+ Đăng ký hồ câu</button>
              <button type="button" class="btn btn-primary" {{on "click" this.openCreate}}>+ Tạo giải đấu</button>
            {{/unless}}
          {{/if}}
        {{/unless}}
      </div>

      {{#if this.error}}
        <div class="sorae-error" role="alert">{{this.error}}</div>
      {{/if}}

      {{#if this.creatingPond}}
        <PondForm @onSave={{this.savePond}} @onCancel={{this.cancelForm}} @busy={{this.busy}} />
      {{else if this.editingPond}}
        <PondForm @pond={{this.pond}} @onSave={{this.savePond}} @onCancel={{this.cancelForm}} @busy={{this.busy}} />
      {{else if this.creating}}
        <TournamentForm @ponds={{this.myPonds}} @pond={{this.pond}} @onSave={{this.save}} @onCancel={{this.cancelForm}} @busy={{this.busy}} />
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
              <p class="sorae-location">{{#if this.item.pond_link}}<a href={{this.item.pond_link}}>{{this.item.pond_name}}</a>{{else}}{{this.item.pond_name}}{{/if}} · {{this.item.address}}</p>
              <ShareTournament @id={{this.item.id}} @path={{this.item.public_path}} @title={{this.item.title}} />
            </div>
          </div>
          <div class="sorae-hero-grid">
            <div><span>Thời gian bắt đầu</span><strong>{{this.item.starts_label}}</strong></div>
            <div><span>Kết thúc</span><strong>{{this.item.ends_label}}</strong></div>
            <div><span>Hình thức</span><strong>{{this.item.fishing_type}}</strong></div>
            <div><span>Lệ phí</span><strong class="sorae-fee-text">{{this.item.fee_label}}</strong></div>
            <div><span>Đã xác nhận</span><strong>{{this.item.approved_count}} / {{this.item.capacity}} cần thủ</strong></div>
            <div><span>Chủ giải</span><strong>@{{this.item.owner}}</strong></div>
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
          <article class="sorae-panel"><h2>Điều lệ thi đấu</h2><p class="sorae-pre">{{this.item.rules}}</p></article>
          <article class="sorae-panel"><h2>Giải thưởng</h2><p class="sorae-pre">{{if this.item.prizes this.item.prizes "Chủ giải chưa công bố."}}</p></article>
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
                          <form class="sorae-score-form" {{on "submit" (fn this.score r.id)}}>
                            <label>Gram<input name="weight_grams" type="number" required min="0" max="1000000" step="1" value={{r.weight_grams}} /></label>
                            <label>Số cá<input name="fish_count" type="number" required min="0" max="100000" step="1" value={{r.fish_count}} /></label>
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

        <TournamentMedia @data={{this.item}} @manage={{this.item.can_manage}} @onRefresh={{this.reloadMedia}} />
        {{#if this.item.drawn}}
          <article class="sorae-panel">
            <h2>Vị trí câu đã bốc thăm</h2>
            <div class="sorae-seat-grid">
              {{#each this.item.participants as |p|}}
                <div class="sorae-seat"><strong>{{p.seat}}</strong><span>@{{p.username}}</span></div>
              {{/each}}
            </div>
          </article>
        {{/if}}
        {{#if this.item.is_finished}}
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
      {{else}}
        {{#if this.pond}}
          <div class="sorae-pond-hero">
            {{#if this.pond.logo_url}}<img src={{this.pond.logo_url}} alt="Logo hồ câu" />{{/if}}
            <div><h1>{{this.pond.name}}</h1><p>{{this.pond.address}}</p>
            {{#if this.pond.description}}<p class="sorae-pre">{{this.pond.description}}</p>{{/if}}
            <p>{{this.pond.tournament_count}} giải đấu</p></div>
          </div>
          {{#if this.pond.can_manage}}
            <div class="sorae-actions sorae-pond-tools">
              <button class="btn" type="button" {{on "click" this.openEditPond}}>Sửa hồ câu</button>
              <label>Thay logo hồ <input type="file" accept="image/*" disabled={{this.logoBusy}} {{on "change" this.changePondLogo}} /></label>
              {{#if this.pond.logo_url}}<button class="btn" type="button" {{on "click" this.removePondLogo}}>Gỡ logo</button>{{/if}}
            </div>
          {{/if}}
        {{else}}
          <div class="sorae-list-header"><h1>Giải đấu câu cá</h1><p>Danh sách hồ câu trên Sorae.vn</p></div>
          {{#if this.myPonds.length}}
            <div class="sorae-pond-shortcuts"><strong>Hồ bạn quản lý</strong>
              {{#each this.myPonds as |p|}}<a href={{p.link}}>{{p.name}}</a>{{/each}}
            </div>
          {{/if}}
          <div class="sorae-pond-grid">
            {{#each this.ponds as |p|}}
              <a class="sorae-pond-card" href={{p.link}}>
                {{#if p.logo_url}}<img src={{p.logo_url}} alt="Logo hồ câu" />{{/if}}
                <div><h2>{{p.name}}</h2><p>{{p.address}}</p><p>{{p.tournament_count}} giải đấu</p>{{#if p.description}}<p class="sorae-pond-description">{{p.description}}</p>{{/if}}</div>
              </a>
            {{else}}<p>Chưa có hồ câu đăng ký.</p>{{/each}}
          </div>
        {{/if}}
        <h2 class="sorae-list-title">{{this.listTitle}}</h2>
        <div class="sorae-list">
          {{#each this.items as |t|}}
            <article class="sorae-card">
              <div class="sorae-card-top"><span class="sorae-status" data-status={{t.status}}>{{t.status_label}}</span><span class="sorae-muted">{{t.fishing_type}}</span></div>
              <h2><a href={{t.link}}>{{t.title}}</a></h2>
              <p class="sorae-location">{{#if t.pond_link}}<a href={{t.pond_link}}>{{t.pond_name}}</a>{{else}}{{t.pond_name}}{{/if}} · {{t.address}}</p>
              <p>{{t.starts_label}}</p>
              <div class="sorae-card-bottom"><strong class="sorae-fee-text">{{t.fee_label}}</strong><span>{{t.approved_count}} / {{t.capacity}} đã đặt</span></div>
              <progress value={{t.approved_count}} max={{t.capacity}} aria-label="Số cần thủ đã xác nhận"></progress>
              <a class="sorae-card-link" href={{t.link}}>Xem giải đấu →</a>
            </article>
          {{else}}
            <div class="sorae-empty"><h2>Chưa có giải đấu</h2><p>Giải đấu sẽ xuất hiện tại đây sau khi chủ hồ công bố.</p></div>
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
