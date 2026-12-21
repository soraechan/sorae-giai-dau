import Component from "@glimmer/component";
import { on } from "@ember/modifier";

export default class TournamentForm extends Component {
  get item() {
    return this.args.item || {};
  }

  get fee() {
    return this.item.fee_vnd ?? 0;
  }

  <template>
    <form class="sorae-form" {{on "submit" @onSave}}>
      <h2>{{if @item "Chỉnh sửa giải đấu" "Tạo giải đấu mới"}}</h2>
      <label>Tên giải đấu
        <input name="title" value={{this.item.title}} required maxlength="140" placeholder="Ví dụ: Giải câu đài mở rộng" />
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
        <label>Số cần thủ tối đa
          <input type="number" name="capacity" min="1" max="500" step="1" value={{this.item.capacity}} required />
        </label>
        <label>Bắt đầu (giờ Việt Nam)
          <input type="datetime-local" name="starts_at" value={{this.item.starts_at}} required />
        </label>
        <label>Kết thúc (giờ Việt Nam)
          <input type="datetime-local" name="ends_at" value={{this.item.ends_at}} required />
        </label>
        <label>Lệ phí (VND/người)
          <input type="number" name="fee_vnd" min="0" max="100000000" step="1" value={{this.fee}} required />
        </label>
      </div>
      <label>Điều lệ thi đấu
        <textarea name="rules" rows="6" maxlength="10000" required>{{this.item.rules}}</textarea>
      </label>
      <p class="sorae-note">Xếp hạng theo tổng trọng lượng cá (gram), sau đó theo số cá; bằng cả hai chỉ số thì đồng hạng.</p>
      <label>Cơ cấu giải thưởng
        <textarea name="prizes" rows="4" maxlength="5000">{{this.item.prizes}}</textarea>
      </label>
      <p class="sorae-note">Không thể sửa thông tin giải sau khi có đăng ký. Lệ phí chỉ là thông tin; plugin chưa xử lý thanh toán.</p>
      <div class="sorae-actions">
        <button type="submit" class="btn btn-primary" disabled={{@busy}}>{{if @item "Lưu thay đổi" "Công bố giải đấu"}}</button>
        <button type="button" class="btn" {{on "click" @onCancel}} disabled={{@busy}}>Quay lại</button>
      </div>
    </form>
  </template>
}
