import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";

const formatKg = (g) => g == null ? "—" : (g / 1000).toLocaleString("vi-VN", { maximumFractionDigits: 3 }) + " kg";
const formatTime = (iso) => iso ? new Date(iso).toLocaleTimeString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh", hour: "2-digit", minute: "2-digit" }) : "";

const MAX_SOURCE_PHOTO = 20 * 1024 * 1024;
const MAX_COMPRESSED_PHOTO = 900 * 1024;
const MAX_PHOTO_EDGE = 1600;

// Decode on the device and re-encode JPEG, discarding EXIF metadata.
// This is uploaded through Discourse's existing storage (R2 when configured).
async function compressPhoto(file) {
  if (!file || !file.size) { throw new Error("Chưa chọn ảnh."); }
  if (file.size > MAX_SOURCE_PHOTO) { throw new Error("Ảnh gốc tối đa 20 MB."); }
  if (file.type && !file.type.startsWith("image/")) { throw new Error("Chỉ chấp nhận tệp ảnh."); }
  let image;
  let objectUrl;
  try {
    if (typeof createImageBitmap === "function") {
      try { image = await createImageBitmap(file); } catch { /* fallback for browsers that cannot decode via bitmap */ }
    }
    if (!image) {
      objectUrl = URL.createObjectURL(file);
      image = await new Promise((resolve, reject) => {
        const img = new Image();
        img.onload = () => resolve(img);
        img.onerror = () => reject(new Error("Điện thoại/trình duyệt chưa đọc được ảnh này. Hãy dùng JPEG, PNG hoặc WebP."));
        img.src = objectUrl;
      });
    }
    const iw = image.naturalWidth || image.width;
    const ih = image.naturalHeight || image.height;
    if (!iw || !ih) { throw new Error("Ảnh không hợp lệ."); }
    const canvas = document.createElement("canvas");
    const ctx = canvas.getContext("2d");
    if (!ctx) { throw new Error("Thiết bị không hỗ trợ nén ảnh."); }
    let scale = Math.min(1, MAX_PHOTO_EDGE / Math.max(iw, ih));
    let data = "";
    for (let pass = 0; pass < 5; pass++) {
      canvas.width = Math.max(1, Math.round(iw * scale));
      canvas.height = Math.max(1, Math.round(ih * scale));
      ctx.fillStyle = "#ffffff";
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.drawImage(image, 0, 0, canvas.width, canvas.height);
      for (const quality of [0.87, 0.78, 0.68, 0.58]) {
        data = canvas.toDataURL("image/jpeg", quality);
        const bytes = Math.ceil(data.split(",")[1].length * 3 / 4);
        if (data.startsWith("data:image/jpeg;base64,") && bytes <= MAX_COMPRESSED_PHOTO) {
          return { data, bytes, width: canvas.width, height: canvas.height };
        }
      }
      scale *= 0.8;
    }
    throw new Error("Không thể nén ảnh xuống dung lượng yêu cầu.");
  } finally {
    if (objectUrl) { URL.revokeObjectURL(objectUrl); }
    image?.close?.();
  }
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
  @tracked photoData = "";
  @tracked photoInfo = "";
  @tracked photoBusy = false;
  @tracked photoError = "";
  @tracked showWeigh = false;
  @tracked draftSeat = null;
  @tracked activeMove = false;
  photoSequence = 0;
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
    this.photoSequence++;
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
    const medals = { 1: "🥇 1", 2: "🥈 2", 3: "🥉 3" };
    return this.data.seats.map((s) => ({
      ...s,
      weight_label: s.weight_grams != null ? formatKg(s.weight_grams) : "",
      min_label: s.min_weight_grams != null ? formatKg(s.min_weight_grams) : "",
      rank_badge: medals[s.top_rank] || "",
      latest: s.number === this.data.latest_seat,
      selected: s.number === this.activeSeat,
      selected_for_weigh: s.number === this.draftSeat,
      option_label: `Ô ${s.number}${s.angler_label ? " · " + s.angler_label : ""}`,
      photo_label: `Xem ảnh đối chứng ô ${s.number}`,
      aria_label: `Ô ${s.number}, ${s.occupied ? "có người ngồi" : "trống"}, ${s.count} lượt cân${s.top_rank ? ", top " + s.top_rank : ""}${s.min_weight_grams != null ? ", cá nhỏ nhất" : ""}`,
    }));
  }

  get currentSeat() { return this.seats.find((s) => s.number === this.activeSeat); }
  get occupiedSeats() { return this.seats.filter((s) => s.occupied); }
  get vacantSeats() { return this.seats.filter((s) => !s.occupied); }
  get canManageSeats() { return this.showManage && (this.isOpen || this.isRunning); }
  get canReport() { return this.showManage && this.isRunning; }
  get submittingPhoto() { return this.busy || this.photoBusy; }
  get noMoveTargets() { return this.vacantSeats.length === 0; }
  get missingDraftSeat() { return this.draftSeat == null; }
  get seatEvents() {
    const names = { check_in: "Nhận ô", move: "Đổi ô", check_out: "Trả ô" };
    return (this.data.seat_events || []).map((e) => ({ ...e, label: names[e.action] }));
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

  @action openWeigh(n) {
    if (!this.canReport || this.busy) { return; }
    const requested = Number(n);
    const found = this.seats.find((s) => s.number === requested);
    this.draftSeat = found?.number || this.occupiedSeats[0]?.number || null;
    this.clearPhoto();
    this.error = "";
    this.showWeigh = true;
    requestAnimationFrame(() => document.getElementById("sorae-weigh-seat")?.focus());
  }

  @action closeWeigh() {
    if (this.busy) { return; }
    this.showWeigh = false;
    this.error = "";
    this.clearPhoto();
    requestAnimationFrame(() => document.getElementById("sorae-report-fab")?.focus());
  }

  @action modalKeydown(event) {
    if (event.key === "Escape") {
      event.preventDefault();
      this.closeWeigh();
    } else if (event.key === "Tab") {
      const controls = Array.from(event.currentTarget.querySelectorAll("button:not(:disabled), input:not(:disabled), select:not(:disabled), a[href]"));
      if (!controls.length) { event.preventDefault(); return; }
      const first = controls[0];
      const last = controls[controls.length - 1];
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
      }
    }
  }

  @action setWeighSeat(event) {
    const value = Number(event.target.value);
    this.draftSeat = value > 0 ? value : null;
  }

  @action clearPhoto() {
    this.photoSequence++;
    this.photoData = "";
    this.photoInfo = "";
    this.selectedFile = "";
    this.photoError = "";
    this.photoBusy = false;
    // Clear native file selections so the same image can be chosen again.
    for (const id of ["sorae-camera-photo", "sorae-library-photo"]) {
      const input = document.getElementById(id);
      if (input) { input.value = ""; }
    }
  }

  @action async photoChange(event) {
    const file = event.target.files?.[0];
    if (!file) { return; }
    this.clearPhoto();
    const seq = ++this.photoSequence;
    this.selectedFile = file.name;
    this.photoBusy = true;
    try {
      const result = await compressPhoto(file);
      if (seq !== this.photoSequence || this.isDestroying || this.isDestroyed) { return; }
      this.photoData = result.data;
      this.photoInfo = `${Math.ceil(file.size / 1024)} KB → ${Math.ceil(result.bytes / 1024)} KB · ${result.width} × ${result.height}`;
    } catch (error) {
      if (seq === this.photoSequence) { this.photoError = error.message || "Không xử lý được ảnh."; }
    } finally {
      if (seq === this.photoSequence) { this.photoBusy = false; }
    }
  }

  @action saveWeighing(event) {
    event.preventDefault();
    if (this.photoBusy || this.busy) { return; }
    if (this.photoError) { this.error = "Hãy chọn lại hoặc xóa ảnh lỗi."; return; }
    if (this.data.photo_required && !this.photoData) { this.error = "Giải này yêu cầu ảnh xác nhận."; return; }
    if (!this.draftSeat) { this.error = "Hãy chọn ô câu."; return; }
    const fd = new FormData(event.currentTarget);
    fd.delete("camera_photo");
    fd.delete("library_photo");
    const payload = Object.fromEntries(fd);
    payload.seat = this.draftSeat;
    payload.photo_data = this.photoData;
    this.perform(async () => {
      await ajax(`/giai-dau/${this.data.id}/weighings.json`, { type: "POST", data: payload });
      this.showWeigh = false;
      this.clearPhoto();
      this.activeSeat = Number(payload.seat);
      requestAnimationFrame(() => document.getElementById("sorae-report-fab")?.focus());
    });
  }

  @action checkIn(event) {
    event.preventDefault();
    if (!this.currentSeat || this.currentSeat.occupied || !this.canManageSeats) { return; }
    const payload = Object.fromEntries(new FormData(event.currentTarget));
    payload.seat = this.currentSeat.number;
    payload.seat_action = "check_in";
    this.perform(() => ajax(`/giai-dau/${this.data.id}/seat-status.json`, { type: "POST", data: payload }));
  }

  @action checkOut(n) {
    if (!this.canManageSeats || !window.confirm(`Trả ô ${n}? Kết quả cân trước đó vẫn được giữ.`)) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/seat-status.json`, { type: "POST", data: { seat: n, seat_action: "check_out" } }));
  }

  @action toggleMove() { this.activeMove = !this.activeMove; }

  @action moveSeat(event) {
    event.preventDefault();
    if (!this.currentSeat?.occupied || !this.canManageSeats) { return; }
    const target = Number(new FormData(event.currentTarget).get("target_seat"));
    if (!target || !window.confirm(`Đổi ô ${this.currentSeat.number} sang ô ${target}? Kết quả cũ vẫn tính theo ô đã cân.`)) { return; }
    const payload = { seat: this.currentSeat.number, target_seat: target, seat_action: "move" };
    this.perform(async () => {
      await ajax(`/giai-dau/${this.data.id}/seat-status.json`, { type: "POST", data: payload });
      this.activeSeat = target;
      this.activeMove = false;
    });
  }

  @action voidWeighing(id) {
    const reason = window.prompt("Lý do hủy lượt cân (lượt cân bị hủy không còn tính giải):");
    if (reason === null) { return; }
    this.perform(() => ajax(`/giai-dau/${this.data.id}/weighings/${id}/void.json`, { type: "POST", data: { reason } }));
  }

  @action chooseSeat(n) {
    this.activeSeat = this.activeSeat === n ? null : n;
    this.activeMove = false;
    this.refresh();
  }

  @action clearSeat() {
    this.activeSeat = null;
    this.activeMove = false;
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
        <div><span>Suất chưa đặt</span><strong>{{this.data.available_count}}</strong></div>
        <div><span>Đang có người ngồi</span><strong>{{this.data.occupied_count}} / {{this.data.capacity}}</strong></div>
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
            {{#if this.isRunning}}
              <button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" (fn this.openWeigh 0)}}>+ Báo cá / Cân cá</button>
              <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.transition "finished")}}>Kết thúc &amp; công bố</button>
            {{/if}}
          </div></div>
          {{#if this.canChangeCount}}
            <form class="sl-inline-form" {{on "submit" this.saveCount}}>
              <label>Số ô đã đặt (Zalo, trực tiếp, điện thoại…)
                <input type="number" required min={{this.data.occupied_count}} max={{this.data.capacity}} step="1" value={{this.draftCount}} {{on "input" this.setCount}} />
              </label>
              <button type="submit" class="sl-btn sl-primary" disabled={{this.busy}}>Cập nhật số ô</button>
            </form>
            <p class="sl-muted">Số suất đặt và số ô có người ngồi là hai thông tin riêng. Bấm từng ô để nhận, đổi hoặc trả ô. Nhận ô mới tự nâng số đã đặt nếu cần; trả ô không tự giảm số đã đặt.</p>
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
                  <span>{{r.species}}</span>{{#if r.weigh_note}}<span class="sl-weigh-note">{{r.weigh_note}}</span>{{/if}}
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
        <div class="sl-seat-legend">
          <span><i></i>Trống / chưa nhận ô</span>
          <span><i class="sl-dot-occupied"></i>Có người ngồi</span>
          <span><i class="sl-dot-fish"></i>Đã cân</span>
          <span><i class="sl-dot-rank"></i>Top 1–3 cá lớn</span>
          <span><i class="sl-dot-small"></i>Cá nhỏ nhất</span>
          <span>📷 Ảnh cân cá</span>
        </div>
        <div class="sl-seats sl-seats-v3">
          {{#each this.seats as |s|}}
            <div class="sl-seat-tile" data-occupied={{if s.occupied "yes" "no"}} data-has-fish={{if s.count "yes" "no"}} data-rank={{s.top_rank}} data-min={{if s.min_label "yes" "no"}} data-latest={{if s.latest "yes" "no"}}>
              <button type="button" class="sl-seat sl-seat-v3" aria-label={{s.aria_label}} aria-pressed={{s.selected}} {{on "click" (fn this.chooseSeat s.number)}}>
                <span class="sl-seat-badges">
                  {{#if s.rank_badge}}<span class="sl-rank-badge">{{s.rank_badge}}</span>{{/if}}
                  {{#if s.min_label}}<span class="sl-min-badge">🐟 Min</span>{{/if}}
                </span>
                <strong>{{s.number}}</strong>
                {{#if s.occupied}}
                  <span class="sl-occupied-label"><i></i>{{if s.angler_label s.angler_label "Đang câu"}}</span>
                {{/if}}
                {{#if s.weight_label}}<span class="sl-seat-weight">{{s.weight_label}}</span>{{else if s.count}}<span>{{s.count}} lượt cân</span>{{/if}}
                {{#if s.min_label}}<span class="sl-min-weight">Min {{s.min_label}}</span>{{/if}}
              </button>
              {{#if s.photo_url}}
                <a href={{s.photo_url}} target="_blank" rel="noopener noreferrer" class="sl-seat-photo" aria-label={{s.photo_label}} title={{s.photo_label}}>📷</a>
              {{/if}}
            </div>
          {{/each}}
        </div>
        {{#if this.currentSeat}}
          <div class="sl-seat-detail">
            <div class="sl-section-head">
              <div>
                <h3>Ô {{this.currentSeat.number}} · {{if this.currentSeat.occupied "Có người ngồi" "Trống"}}</h3>
                <p class="sl-muted">{{if this.currentSeat.angler_label this.currentSeat.angler_label ""}} · {{this.currentSeat.count}} lượt cân</p>
              </div>
              <button class="sl-btn" type="button" {{on "click" this.clearSeat}}>Bỏ chọn</button>
            </div>
            {{#if this.canManageSeats}}
              {{#if this.currentSeat.occupied}}
                <div class="sl-header-actions">
                  {{#if this.canReport}}<button type="button" class="sl-btn sl-primary" disabled={{this.busy}} {{on "click" (fn this.openWeigh this.currentSeat.number)}}>+ Báo cá ô {{this.currentSeat.number}}</button>{{/if}}
                  <button type="button" class="sl-btn" disabled={{this.noMoveTargets}} {{on "click" this.toggleMove}}>Đổi ô</button>
                  <button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.checkOut this.currentSeat.number)}}>Trả ô</button>
                </div>
                {{#if this.activeMove}}
                  <form class="sl-inline-form" {{on "submit" this.moveSeat}}>
                    <label>Chọn ô trống
                      <select name="target_seat" required>
                        <option value="">Chọn ô đích</option>
                        {{#each this.vacantSeats as |s|}}<option value={{s.number}}>Ô {{s.number}}</option>{{/each}}
                      </select>
                    </label>
                    <button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Xác nhận đổi ô</button>
                  </form>
                {{/if}}
              {{else}}
                <form class="sl-inline-form" {{on "submit" this.checkIn}}>
                  <label>Tên hiển thị công khai (không bắt buộc, tối đa 50 ký tự)
                    <input name="angler_label" maxlength="50" placeholder="Ví dụ: Anh Nam / Cần thủ A" />
                  </label>
                  <button class="sl-btn sl-primary" type="submit" disabled={{this.busy}}>Nhận ô / Đang câu</button>
                  {{#if this.canReport}}<button type="button" class="sl-btn" disabled={{this.busy}} {{on "click" (fn this.openWeigh this.currentSeat.number)}}>Báo cá ô này</button>{{/if}}
                </form>
              {{/if}}
            {{/if}}
            {{#if this.currentSeat.photo_url}}<a class="sl-btn" href={{this.currentSeat.photo_url}} target="_blank" rel="noopener noreferrer">📷 Xem ảnh cân mới nhất</a>{{/if}}
            <p class="sl-muted">Nhật ký bên trên đã được lọc theo ô này. Đổi/trả ô không di chuyển kết quả cân cũ.</p>
          </div>
        {{/if}}
        <p class="sl-muted">Trạng thái có người ngồi do chủ hồ nhận/trả ô. Thành tích cân cá là lịch sử độc lập.</p>
      </section>

      {{#if this.showManage}}
        <section class="sl-panel">
          <details class="sl-seat-events">
            <summary>Nhật ký nhận / đổi / trả ô (20 thao tác gần nhất)</summary>
            {{#each this.seatEvents as |e|}}
              <div class="sl-seat-event">{{e.time_label}} · {{e.label}} · Ô {{e.seat}}{{#if e.target_seat}} → Ô {{e.target_seat}}{{/if}} {{#if e.angler_label}} · {{e.angler_label}}{{/if}}</div>
            {{else}}<p class="sl-muted">Chưa có thao tác nhận chỗ.</p>{{/each}}
          </details>
        </section>
      {{/if}}

      {{#unless this.tv}}
        <div class="sl-info-grid">
          <section class="sl-panel"><h2>Giá ca câu</h2><p class="sl-pre">{{this.fee}}</p></section>
          <section class="sl-panel"><h2>Điều lệ giải</h2><p class="sl-pre">{{this.data.rules}}</p>{{#if this.data.prizes}}<h3>Giải thưởng khác</h3><p class="sl-pre">{{this.data.prizes}}</p>{{/if}}</section>
        </div>
      {{/unless}}
      {{#if this.canReport}}
        <button type="button" class="sl-fab" id="sorae-report-fab" disabled={{this.busy}} {{on "click" (fn this.openWeigh 0)}}>+ Báo cá / Cân cá</button>
      {{/if}}
      {{#if this.showWeigh}}
        <div class="sl-modal-backdrop">
          <section class="sl-modal" role="dialog" aria-modal="true" aria-labelledby="sorae-weigh-title" {{on "keydown" this.modalKeydown}}>
            <div class="sl-section-head"><h2 id="sorae-weigh-title">Báo cá / Cân cá</h2><button class="sl-btn" type="button" disabled={{this.busy}} {{on "click" this.closeWeigh}}>Đóng</button></div>
            {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p>{{/if}}
            <form class="sl-weight-form" {{on "submit" this.saveWeighing}}>
              <div class="sl-fields">
                <label>Ô số
                  <select id="sorae-weigh-seat" name="seat" required {{on "change" this.setWeighSeat}}>
                    <option value="" selected={{this.missingDraftSeat}}>Chọn ô câu</option>
                    <optgroup label="Đang có người ngồi">
                      {{#each this.occupiedSeats as |s|}}<option value={{s.number}} selected={{s.selected_for_weigh}}>{{s.option_label}}</option>{{/each}}
                    </optgroup>
                    <optgroup label="Ô chưa nhận chỗ">
                      {{#each this.vacantSeats as |s|}}<option value={{s.number}} selected={{s.selected_for_weigh}}>Ô {{s.number}}</option>{{/each}}
                    </optgroup>
                  </select>
                </label>
                <label>Trọng lượng (kg)<input name="weight_kg" type="number" required min="0.001" max="1000" step="0.001" placeholder="7.09" /></label>
                <label>Loại cá (nếu có)<input name="species" maxlength="80" value={{this.data.qualifying_species}} placeholder="Cá chép" /></label>
                <label>Giờ cân (bỏ trống = hiện tại)<input name="weighed_at" type="datetime-local" /></label>
              </div>
              <label>Ghi chú ngắn (công khai, tối đa 250 ký tự)<input name="weigh_note" maxlength="250" placeholder="Ví dụ: Cân tại ô, tiếp tục thả cá" /></label>
              <div class="sl-photo-chooser">
                <label class="sl-photo-pick">📷 Chụp ảnh cân cá
                  <input id="sorae-camera-photo" name="camera_photo" type="file" accept="image/*" capture="environment" {{on "change" this.photoChange}} />
                </label>
                <label class="sl-photo-pick">Chọn ảnh từ máy
                  <input id="sorae-library-photo" name="library_photo" type="file" accept="image/*" {{on "change" this.photoChange}} />
                </label>
              </div>
              {{#if this.photoBusy}}<p class="sl-muted" role="status">Đang nén ảnh trên thiết bị…</p>{{/if}}
              {{#if this.photoError}}<p class="sl-warning">{{this.photoError}}</p><button type="button" class="sl-btn" {{on "click" this.clearPhoto}}>Xóa ảnh lỗi</button>{{/if}}
              {{#if this.photoData}}
                <div class="sl-photo-preview"><img src={{this.photoData}} alt="Ảnh minh chứng sẽ tải lên" /><div><strong>{{this.selectedFile}}</strong><p class="sl-muted">{{this.photoInfo}}</p><button class="sl-btn" type="button" {{on "click" this.clearPhoto}}>Bỏ ảnh</button></div></div>
              {{/if}}
              <p class="sl-muted">{{if this.data.photo_required "Bắt buộc có ảnh." "Ảnh không bắt buộc."}} Ảnh được giảm kích thước trên điện thoại, sẽ được đăng công khai. Nếu ô chưa nhận chỗ thì báo cá không tự nhận chỗ.</p>
              <button type="submit" class="sl-btn sl-primary sl-submit" disabled={{this.submittingPhoto}}>Nhà hồ xác nhận &amp; lưu cân</button>
            </form>
          </section>
        </div>
      {{/if}}
      <footer class="sl-footer">Sorae.vn · Tự cập nhật khoảng 10 giây một lần · {{if this.sync_error "Đang kết nối lại" "Đang đồng bộ"}}</footer>
    </section>
  </template>
}
