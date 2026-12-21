import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";

export default class TournamentForm extends Component {
  @tracked mode = "live";
  @tracked awardMode = "both";

  constructor(...args) {
    super(...args);
    this.mode = this.args.item?.mode || "live";
    this.awardMode = this.args.item?.award_mode || "both";
  }

  get item() {
    return this.args.item || {};
  }

  get isLive() { return this.mode === "live"; }
  get isRegistered() { return !this.isLive; }
  get isBoth() { return this.awardMode === "both"; }
  get isBiggest() { return this.awardMode === "biggest"; }
  get isSmallest() { return this.awardMode === "smallest"; }
  get biggestEnabled() { return !this.isSmallest; }
  get smallestEnabled() { return !this.isBiggest; }

  get fee() {
    return this.item.fee_text ?? (this.item.fee_vnd ? this.item.fee_vnd.toLocaleString("vi-VN") + " đ/người" : "");
  }

  get oneAward() { return this.item.one_award_per_seat !== false; }

  @action chooseMode(event) { this.mode = event.target.value; }
  @action chooseAward(event) { this.awardMode = event.target.value; }

  <template>
    <form class="sorae-form" {{on "submit" @onSave}}>
      <h2>{{if @item "Chỉnh sửa giải đấu" "Tạo giải đấu mới"}}</h2>
      <label>Chế độ tổ chức
        <select name="mode" {{on "change" this.chooseMode}}>
          <option value="live" selected={{this.isLive}}>LIVE – Chủ hồ điều hành theo số ô</option>
          <option value="registered" selected={{this.isRegistered}}>Giải đăng ký tài khoản – bốc thăm, tổng trọng lượng</option>
        </select>
      </label>
      <p class="sorae-note">{{if this.isLive "Chủ hồ tự cập nhật số suất đã đặt và từng lượt cân. Cần thủ chỉ xem, không cần tài khoản để tham gia." "Cần thủ đăng ký trên Sorae; chủ hồ duyệt, bốc thăm và chấm điểm."}}</p>
      <label>Tên giải đấu
        <input name="title" value={{this.item.title}} required maxlength="140" placeholder="Ví dụ: Săn chép – Cá to cá nhỏ" />
      </label>
      <div class="sorae-form-grid">
        <label>Tên hồ câu
          <input name="pond_name" value={{this.item.pond_name}} required maxlength="140" />
        </label>
        <label>Địa chỉ hồ câu
          <input name="address" value={{this.item.address}} required maxlength="250" />
        </label>
        <label>Hình thức câu
          <input name="fishing_type" value={{this.item.fishing_type}} required maxlength="80" placeholder="Câu đài, câu lure, ..." />
        </label>
        <label>{{if this.isLive "Tổng số ô câu" "Số cần thủ tối đa"}}
          <input type="number" name="capacity" min="1" max="500" step="1" value={{this.item.capacity}} required />
        </label>
        <label>Bắt đầu (giờ Việt Nam)
          <input type="datetime-local" name="starts_at" value={{this.item.starts_at}} required />
        </label>
        <label>Kết thúc (giờ Việt Nam)
          <input type="datetime-local" name="ends_at" value={{this.item.ends_at}} required />
        </label>
      </div>
      <label>Lệ phí / Giá ca câu (tùy chọn)
        <textarea name="fee_text" rows="3" maxlength="2000" placeholder="1 ca 5 giờ / 400k&#10;2 ca 10 giờ / 600k">{{this.fee}}</textarea>
      </label>
      {{#if this.isLive}}
        <div class="sorae-form-grid">
          <label>Hạng mục giải
            <select name="award_mode" {{on "change" this.chooseAward}}>
              <option value="both" selected={{this.isBoth}}>Cá to nhất &amp; cá nhỏ nhất</option>
              <option value="biggest" selected={{this.isBiggest}}>Cá to nhất</option>
              <option value="smallest" selected={{this.isSmallest}}>Cá nhỏ nhất</option>
            </select>
          </label>
          <label>Loại cá tính giải (để trống = mọi loại)
            <input name="qualifying_species" maxlength="80" value={{this.item.qualifying_species}} placeholder="Ví dụ: Cá chép" />
          </label>
          <label>Trọng lượng tối thiểu (kg, 0 = không giới hạn)
            <input name="min_weight_kg" type="number" min="0" max="1000" step="0.001" value={{if this.item.min_weight_kg this.item.min_weight_kg "0"}} />
          </label>
          {{#if this.biggestEnabled}}
            <label>Phần thưởng cá to nhất
              <input name="award_biggest" maxlength="250" value={{this.item.award_biggest}} />
            </label>
          {{/if}}
          {{#if this.smallestEnabled}}
            <label>Phần thưởng cá nhỏ nhất
              <input name="award_smallest" maxlength="250" value={{this.item.award_smallest}} />
            </label>
          {{/if}}
        </div>
        <label class="sorae-checkbox"><input name="one_award_per_seat" type="checkbox" value="true" checked={{this.oneAward}} /> Mỗi ô chỉ nhận một giải (ưu tiên giải cá to)</label>
        <label class="sorae-checkbox"><input name="photo_required" type="checkbox" value="true" checked={{this.item.photo_required}} /> Bắt buộc có ảnh xác nhận mỗi lần cân</label>
        <p class="sorae-note">Cân mỗi con một lượt. Xếp hạng theo con lớn nhất của từng ô (con nhỏ nhất nếu chỉ tính cá nhỏ); nếu bằng cân, lượt cân sớm hơn được ưu tiên. Cá không đạt điều kiện vẫn lưu nhật ký nhưng không tính giải.</p>
      {{else}}
        <p class="sorae-note">Xếp hạng theo tổng trọng lượng cá (gram), sau đó theo số cá; bằng cả hai chỉ số thì đồng hạng.</p>
      {{/if}}
      <label>Điều lệ thi đấu
        <textarea name="rules" rows="6" maxlength="10000" required>{{this.item.rules}}</textarea>
      </label>
      <label>Thông tin giải thưởng khác
        <textarea name="prizes" rows="4" maxlength="5000">{{this.item.prizes}}</textarea>
      </label>
      <p class="sorae-note">Lệ phí chỉ là thông tin; plugin chưa xử lý thanh toán. Điều lệ của LIVE được khóa khi bắt đầu.</p>
      <div class="sorae-actions">
        <button type="submit" class="btn btn-primary" disabled={{@busy}}>{{if @item "Lưu thay đổi" "Công bố giải đấu"}}</button>
        <button type="button" class="btn" {{on "click" @onCancel}} disabled={{@busy}}>Quay lại</button>
      </div>
    </form>
  </template>
}
