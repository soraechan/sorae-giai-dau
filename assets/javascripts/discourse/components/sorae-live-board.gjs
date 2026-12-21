import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";

const formatKg = (g) => g == null ? "—" : (g / 1000).toLocaleString("vi-VN", { maximumFractionDigits: 3 }) + " kg";
const formatTime = (iso) => iso ? new Date(iso).toLocaleTimeString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh", hour: "2-digit", minute: "2-digit" }) : "";

function readPhoto(file) {
  if (!file || !file.size) { return Promise.resolve(""); }
  if (!["image/jpeg", "image/png", "image/webp"].includes(file.type)) {
    return Promise.reject(new Error("Chỉ chấp nhận ảnh JPEG, PNG hoặc WebP."));
  }
  if (file.size > 3 * 1024 * 1024) {
    return Promise.reject(new Error("Vui lòng chọn ảnh nhỏ hơn 3 MB."));
  }
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result);
    reader.onerror = () => reject(new Error("Không đọc được ảnh."));
    reader.readAsDataURL(file);
  });
}

export default class LiveBoard extends Component {
  @tracked data;
  @tracked busy = false;
  @tracked error = "";
  @tracked sync_error = false;
  @tracked now = Date.now();
  @tracked activeSeat = null;
  @tracked draftCount = 0;
  @tracked sound = false;
  @tracked selectedFile = "";
  sequence = 0;
  lastId = null;
  offset = 0;
  context = null;

  constructor(...args) {
    super(...args);
    this.data = this.args.item;
    this.draftCount = this.data.manual_count;
    this.offset = Date.parse(this.data.server_now) - Date.now();
    this.lastId = this.data.latest_id || 0;
    this.poll = setInterval(() => this.refresh(), 10000);
    this.clock = setInterval(() => { this.now = Date.now(); }, 1000);
  }

  willDestroy() {
    super.willDestroy();
    clearInterval(this.poll);
    clearInterval(this.clock);
    this.sequence++;
    this.context?.close()?.catch(() => {});
  }

  get tv() { return this.args.tv; }
  get tvLink() { return `/giai-dau?id=${this.data.id}&tv=true`; }
  get detailLink() { return `/giai-dau?id=${this.data.id}`; }
  get isOpen() { return this.data.status === "open"; }
  get isRunning() { return this.data.status === "running"; }
  get isFinished() { return this.data.status === "finished"; }
  get showManage() { return this.data.can_manage && !this.tv; }
  get canChangeCount() { return this.showManage && (this.isOpen || this.isRunning); }
  get showBiggest() { return this.data.award_mode !== "smallest"; }
  get showSmallest() { return this.data.award_mode !== "biggest"; }
  get biggest() { return this.data.biggest ? this.decorate(this.data.biggest) : null; }
  get smallest() { return this.data.smallest ? this.decorate(this.data.smallest) : null; }
  get ranking() {
    const rows = this.data.ranking.map((r) => this.decorate(r));
    return this.tv ? rows.slice(0, 10) : rows;
  }
  get history() {
    const rows = this.data.history.map((r) => ({
      ...this.decorate(r),
      can_void: this.showManage && this.isRunning && !r.voided,
    }));
    return this.tv ? rows.slice(0, 6) : rows;
  }
  get seats() {
    return this.data.seats.map((s) => ({
      ...s,
      weight_label: s.weight_grams ? formatKg(s.weight_grams) : "",
      winner: (this.data.biggest?.seat === s.number && "biggest") || (this.data.smallest?.seat === s.number && "smallest") || "",
      latest: s.number === this.data.latest_seat,
      selected: s.number === this.activeSeat,
    }));
  }
  get fee() { return this.data.fee_text || (this.data.fee_vnd ? this.data.fee_vnd.toLocaleString("vi-VN") + " đ/người" : "Chưa thu phí"); }
  get endClock() { return formatTime(this.data.ends_at_iso); }
  get startClock() { return formatTime(this.data.starts_at_iso); }
  get timer() {
    if (this.isFinished) { return "Đã kết thúc"; }
    if (this.data.status === "cancelled") { return "Đã hủy"; }
    const remaining = Math.max(0, Math.floor((Date.parse(this.data.ends_at_iso) - (this.now + this.offset)) / 1000));
    if (!remaining) { return "Hết giờ dự kiến"; }
    if (this.isOpen && Date.parse(this.data.starts_at_iso) > this.now + this.offset) { return "Chưa bắt đầu"; }
    const hh = String(Math.floor(remaining / 3600)).padStart(2, "0");
    const mm = String(Math.floor(remaining % 3600 / 60)).padStart(2, "0");
    const ss = String(remaining % 60).padStart(2, "0");
    return `${hh}:${mm}:${ss}`;
  }
  get rankingTitle() { return this.data.award_mode === "smallest" ? "Xếp hạng cá nhỏ theo ô" : "Xếp hạng cá lớn theo ô"; }
  get selectedSeatLabel() { return this.activeSeat ? `Nhật ký ô ${this.activeSeat}` : "Nhật ký cân cá"; }
  get eligibleText() {
    const fish = this.data.qualifying_species || "Mọi loại cá";
    const weight = this.data.min_weight_kg;
    return fish + (Number(weight) > 0 ? ` · tối thiểu ${Number(weight).toLocaleString("vi-VN")} kg` : "");
  }
  decorate(r) {
    return { ...r, weight_label: formatKg(r.weight_grams), clock: formatTime(r.weighed_at) };
  }

  async refresh(force = false) {
    if (this.isDestroying || this.isDestroyed || (this.busy && !force)) { return; }
    const seq = ++this.sequence;
    try {
      const result = await ajax(`/giai-dau/${this.data.id}.json`, { data: this.activeSeat ? { seat: this.activeSeat } : {} });
      if (seq !== this.sequence || this.isDestroying || this.isDestroyed) { return; }
      const previous = this.lastId;
      this.lastId = result.latest_id || 0;
      this.data = result;
      this.offset = Date.parse(result.server_now) - Date.now();
      this.sync_error = false;
      if (this.sound && this.lastId > previous) { this.beep(); }
    } catch {
      if (seq === this.sequence && !this.isDestroying && !this.isDestroyed) { this.sync_error = true; }
    }
  }

  async perform(task) {
    if (this.busy) { return; }
    this.busy = true;
    this.error = "";
    try {
      await task();
      await this.refresh(true);
      this.draftCount = this.data.manual_count;
    } catch (error) {
      const details = error?.jqXHR?.responseJSON || error?.responseJSON;
      this.error = details?.errors?.join(". ") || error?.message || "Không thực hiện được thao tác.";
    } finally { this.busy = false; }
  }

  @action setCount(event) {
    this.draftCount = event.target.value;
  }

  @action saveCount(event) {
    event.preventDefault();
    this.perform(() => ajax(`/giai-dau/${this.data.id}/live-count.json`, { type: "POST", data: { manual_count: this.draftCount } }));
  }

  @action transition(target) {
    const messages = {
      running: "Bắt đầu giải LIVE? Không cần duyệt danh sách hay bốc thăm.",
      finished: "Kết thúc giải và chốt kết quả? Sẽ không sửa được lượt cân.",
      cancelled: "Bạn muốn hủy giải này?",
    };
    if (!window.confirm(messages[target])) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/transition.json`, { type: "POST", data: { target } }));
  }

  @action photoChange(event) {
    this.selectedFile = event.target.files[0]?.name || "";
  }

  @action saveWeighing(event) {
    event.preventDefault();
    const form = event.currentTarget;
    const fd = new FormData(form);
    const photo = fd.get("photo");
    fd.delete("photo");
    const payload = Object.fromEntries(fd);
    this.perform(async () => {
      payload.photo_data = await readPhoto(photo);
      await ajax(`/giai-dau/${this.data.id}/weighings.json`, { type: "POST", data: payload });
      form.reset();
      this.selectedFile = "";
    });
  }

  @action voidWeighing(id) {
    const reason = window.prompt("Lý do hủy lượt cân (lượt cân bị hủy không còn tính giải):");
    if (reason === null) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/weighings/${id}/void.json`, { type: "POST", data: { reason } }));
  }

  @action chooseSeat(n) {
    this.activeSeat = this.activeSeat === n ? null : n;
    this.refresh();
  }

  @action clearSeat() {
    this.activeSeat = null;
    this.refresh();
  }

  @action refreshNow() { this.refresh(); }

  @action fullscreen() {
    const el = document.getElementById("sorae-live-tv");
    if (el?.requestFullscreen) { el.requestFullscreen().catch(() => {}); }
  }

  beep() {
    const ctx = this.context;
    if (!ctx || ctx.state !== "running") { return; }
    const tone = ctx.createOscillator();
    const gain = ctx.createGain();
    tone.type = "sine";
    tone.frequency.value = 660;
    gain.gain.setValueAtTime(0.1, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.35);
    tone.connect(gain).connect(ctx.destination);
    tone.start();
    tone.stop(ctx.currentTime + 0.36);
  }

  @action async toggleSound() {
    if (this.sound) { this.sound = false; return; }
    try {
      const AudioCtor = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtor) { return; }
      this.context ||= new AudioCtor();
      await this.context.resume();
      this.sound = true;
      this.beep();
    } catch { this.sound = false; }
  }

  <template>
    <section class={{if this.tv "sorae-live sorae-live-tv" "sorae-live"}} id={{if this.tv "sorae-live-tv" "sorae-live-detail"}}>
      <header class="sl-header">
        <div>
          <div class="sl-live-status" data-status={{this.data.status}}>{{this.data.status_label}} · SORAE LIVE</div>
          <h1>{{this.data.title}}</h1>
          <p>{{this.data.pond_name}} · {{this.data.address}}</p>
        </div>
        <div class="sl-header-actions">
          {{#if this.tv}}
            <a class="sl-btn" href={{this.detailLink}}>Thoát TV</a>
            <button class="sl-btn" type="button" {{on "click" this.fullscreen}}>Toàn màn hình</button>
          {{else}}
            <a class="sl-btn sl-primary" href={{this.tvLink}} target="_blank" rel="noopener">Trình chiếu TV</a>
          {{/if}}
          <button class="sl-btn" type="button" {{on "click" this.toggleSound}}>{{if this.sound "Tắt chuông" "Bật chuông"}}</button>
        </div>
      </header>
      <div class="sl-time">
        <div><span>Giờ thi đấu</span><strong>{{this.startClock}} – {{this.endClock}}</strong></div>
        <div class="sl-countdown"><span>{{if this.isFinished "Kết quả chính thức" "Thời gian còn lại"}}</span><strong>{{this.timer}}</strong></div>
        <div><span>{{if this.isFinished "Kết thúc thực tế" "Kết thúc dự kiến"}}</span><strong>{{if this.isFinished this.data.finished_at this.endClock}}</strong></div>
      </div>

      {{#if this.sync_error}}
        <p class="sl-warning" role="status">Mất kết nối cập nhật. Đang thử lại… <button type="button" class="sl-btn" {{on "click" this.refreshNow}}>Tải lại dữ liệu</button></p>
      {{/if}}
      {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}

      <div class="sl-stats">
        <div><span>Đã đặt / tổng số ô</span><strong>{{this.data.manual_count}} / {{this.data.capacity}}</strong><progress max={{this.data.capacity}} value={{this.data.manual_count}}></progress></div>
        <div><span>Ô còn trống (theo chủ hồ)</span><strong>{{this.data.available_count}}</strong></div>
        <div><span>Lượt cân / con cá</span><strong>{{this.data.weigh_count}}</strong></div>
        <div><span>Ô đã lên cá</span><strong>{{this.data.caught_seat_count}}</strong></div>
        <div><span>Cá đủ điều kiện</span><strong>{{this.data.eligible_count}}</strong></div>
      </div>

      {{#if this.showManage}}
        <section class="sl-panel sl-management">
          <div class="sl-section-head"><h2>Điều hành của chủ hồ</h2><div class="sl-header-actions">
            {{#if this.data.can_edit}}<button type="button" class="sl-btn" {{on "click" @onEdit}}>Chỉnh sửa giải</button>{{/if}}
            {{#if this.isOpen}}
              <button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" (fn this.transition "running")}}>Bắt đầu LIVE</button>
              <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.transition "cancelled")}}>Hủy giải</button>
            {{/if}}
            {{#if this.isRunning}}<button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" (fn this.transition "finished")}}>Kết thúc &amp; công bố</button>{{/if}}
          </div></div>
          {{#if this.canChangeCount}}
            <form class="sl-inline-form" {{on "submit" this.saveCount}}>
              <label>Số ô đã đặt (Zalo, trực tiếp, điện thoại…)
                <input type="number" required min="0" max={{this.data.capacity}} step="1" value={{this.draftCount}} {{on "input" this.setCount}} />
              </label>
              <button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>Cập nhật số ô</button>
            </form>
            <p class="sl-muted">Số đã đặt do chủ hồ tự cập nhật; không yêu cầu tài khoản cần thủ và không suy ra ô nào đã đặt.</p>
          {{/if}}
          {{#if this.isRunning}}
            <form class="sl-weight-form" {{on "submit" this.saveWeighing}}>
              <h3>Xác nhận một lượt cân cá</h3>
              <div class="sl-fields">
                <label>Ô số<input name="seat" type="number" required min="1" max={{this.data.capacity}} step="1" /></label>
                <label>Trọng lượng (kg)<input name="weight_kg" type="number" required min="0.001" max="1000" step="0.001" placeholder="7.09" /></label>
                <label>Loại cá<input name="species" required maxlength="80" value={{this.data.qualifying_species}} placeholder="Cá chép" /></label>
                <label>Giờ cân (bỏ trống = hiện tại)<input name="weighed_at" type="datetime-local" /></label>
              </div>
              <label>Ảnh xác nhận (JPG/PNG/WebP, tối đa 3 MB)
                <input name="photo" type="file" accept="image/jpeg,image/png,image/webp" required={{this.data.photo_required}} {{on "change" this.photoChange}} />
              </label>
              <p class="sl-muted">Mỗi lượt là một con cá. Ảnh sẽ xuất hiện công khai trên bảng LIVE; chỉ tải ảnh được phép công bố. Kiểm tra giờ cân, ô và số kg trước khi lưu.</p>
              <button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>Nhà hồ xác nhận &amp; lưu cân</button>
            </form>
          {{/if}}
        </section>
      {{/if}}

      <div class="sl-awards">
        {{#if this.showBiggest}}
          <article class="sl-award sl-biggest">
            <div class="sl-award-head"><span>🐟 Cá to nhất</span><span>{{if this.isFinished "Chung cuộc" "Đang dẫn đầu"}}</span></div>
            {{#if this.biggest}}
              <div class="sl-award-main"><div><span>Ô câu</span><strong>{{this.biggest.seat}}</strong></div><div><span>Trọng lượng</span><strong>{{this.biggest.weight_label}}</strong><small>{{this.biggest.clock}} · {{this.biggest.species}}</small></div></div>
            {{else}}
              <p class="sl-no-result">Chưa có cá đủ điều kiện</p>
            {{/if}}
            <div class="sl-prize">{{if this.data.award_biggest this.data.award_biggest "Chưa công bố phần thưởng"}}</div>
          </article>
        {{/if}}
        {{#if this.showSmallest}}
          <article class="sl-award sl-smallest">
            <div class="sl-award-head"><span>🐟 Cá nhỏ nhất</span><span>{{if this.isFinished "Chung cuộc" "Đang dẫn đầu"}}</span></div>
            {{#if this.smallest}}
              <div class="sl-award-main"><div><span>Ô câu</span><strong>{{this.smallest.seat}}</strong></div><div><span>Trọng lượng</span><strong>{{this.smallest.weight_label}}</strong><small>{{this.smallest.clock}} · {{this.smallest.species}}</small></div></div>
            {{else}}
              <p class="sl-no-result">Chưa có cá đủ điều kiện</p>
            {{/if}}
            <div class="sl-prize">{{if this.data.award_smallest this.data.award_smallest "Chưa công bố phần thưởng"}}</div>
          </article>
        {{/if}}
      </div>
      <div class="sl-results-grid">
        <section class="sl-panel">
          <div class="sl-section-head"><h2>{{this.rankingTitle}}</h2><span class="sl-muted">{{if this.isFinished "Chính thức" "Tạm thời"}}</span></div>
          <p class="sl-muted">{{this.eligibleText}}</p>
          <div class="sl-table-wrap">
            <table class="sl-table">
              <thead><tr><th>Hạng</th><th>Ô</th><th>Trọng lượng</th><th>Giờ cân</th></tr></thead>
              <tbody>
                {{#each this.ranking as |r|}}
                  <tr><td>{{r.rank}}</td><td><strong>Ô {{r.seat}}</strong></td><td class="sl-weight">{{r.weight_label}}</td><td>{{r.clock}}</td></tr>
                {{else}}
                  <tr><td colspan="4">Chưa có lượt cân hợp lệ.</td></tr>
                {{/each}}
              </tbody>
            </table>
          </div>
          {{#if this.tv}}<p class="sl-muted">Màn hình TV hiển thị tối đa 10 hạng. Mở trang giải để xem toàn bộ.</p>{{/if}}
        </section>
        <section class="sl-panel">
          <div class="sl-section-head"><h2>{{this.selectedSeatLabel}}</h2>{{#if this.activeSeat}}<button class="sl-btn" type="button" {{on "click" this.clearSeat}}>Tất cả</button>{{/if}}</div>
          <div class="sl-history">
            {{#each this.history as |r|}}
              <article class="sl-history-item">
                {{#if r.photo_url}}
                  <a href={{r.photo_url}} target="_blank" rel="noopener noreferrer"><img src={{r.photo_url}} alt="Ảnh xác nhận lượt cân" loading="lazy" /></a>
                {{else}}
                  <div class="sl-no-photo" aria-label="Không có ảnh">⚖</div>
                {{/if}}
                <div>
                  <strong>{{r.clock}} · Ô {{r.seat}} · {{r.weight_label}}</strong>
                  <span>{{r.species}}</span>
                  {{#if r.voided}}<small class="sl-invalid">Đã hủy: {{r.void_reason}}</small>{{else if r.qualified}}<small class="sl-verified">✓ Nhà hồ xác nhận</small>{{else}}<small class="sl-invalid">Không tính giải: {{r.qualification_note}}</small>{{/if}}
                  {{#if r.can_void}}<button type="button" class="sl-text-btn" disabled={{this.busy}} {{on "click" (fn this.voidWeighing r.id)}}>Hủy lượt cân</button>{{/if}}
                </div>
              </article>
            {{else}}
              <p class="sl-muted">Chưa có lượt cân.</p>
            {{/each}}
          </div>
          <p class="sl-muted">{{if this.tv "6" "50"}} lượt gần nhất; chọn một ô để xem riêng nhật ký.</p>
        </section>
      </div>

      <section class="sl-panel">
        <div class="sl-section-head"><h2>Sơ đồ {{this.data.capacity}} ô câu</h2><span class="sl-muted">Bấm ô để xem nhật ký</span></div>
        <div class="sl-seat-legend"><span><i></i>Chưa cân</span><span><i class="sl-dot-fish"></i>Đã cân</span><span><i class="sl-dot-big"></i>Cá to nhất</span><span><i class="sl-dot-small"></i>Cá nhỏ nhất</span></div>
        <div class="sl-seats">
          {{#each this.seats as |s|}}
            <button type="button" class="sl-seat" data-winner={{s.winner}} data-has-fish={{if s.count "yes" "no"}} data-latest={{if s.latest "yes" "no"}} aria-pressed={{s.selected}} {{on "click" (fn this.chooseSeat s.number)}}>
              <strong>{{s.number}}</strong>
              {{#if s.weight_label}}<span>{{s.weight_label}}</span>{{else if s.count}}<span>{{s.count}} cá</span>{{/if}}
            </button>
          {{/each}}
        </div>
        <p class="sl-muted">Sơ đồ thể hiện các lượt cân, không phải bản đồ đặt chỗ thực tế.</p>
      </section>

      {{#unless this.tv}}
        <div class="sl-info-grid">
          <section class="sl-panel"><h2>Giá ca câu</h2><p class="sl-pre">{{this.fee}}</p></section>
          <section class="sl-panel"><h2>Điều lệ giải</h2><p class="sl-pre">{{this.data.rules}}</p>{{#if this.data.prizes}}<h3>Giải thưởng khác</h3><p class="sl-pre">{{this.data.prizes}}</p>{{/if}}</section>
        </div>
      {{/unless}}
      <footer class="sl-footer">Sorae.vn · Tự cập nhật khoảng 10 giây một lần · {{if this.sync_error "Đang kết nối lại" "Đang đồng bộ"}}</footer>
    </section>
  </template>
}
