import Component from "@glimmer/component";
import { on } from "@ember/modifier";

export default class PondForm extends Component {
  <template>
    <form class="sorae-form" {{on "submit" @onSave}}>
      <h2>{{if @pond "Chỉnh sửa hồ câu" "Đăng ký hồ câu"}}</h2>
      <label>Tên hồ câu<input name="name" value={{@pond.name}} maxlength="140" required placeholder="Hồ câu Chí Kiên" /></label>
      <label>Địa chỉ hồ câu<input name="address" value={{@pond.address}} maxlength="250" required /></label>
      <label>Giới thiệu ngắn<textarea name="description" maxlength="1000" rows="4">{{@pond.description}}</textarea></label>
      <p class="sorae-note">Đường dẫn được tạo từ tên hồ và giữ nguyên khi đổi tên. Bạn có thể thêm logo sau khi lưu hồ.</p>
      <div class="sorae-actions">
        <button class="btn btn-primary" type="submit" disabled={{@busy}}>Lưu hồ câu</button>
        <button class="btn" type="button" disabled={{@busy}} {{on "click" @onCancel}}>Quay lại</button>
      </div>
    </form>
  </template>
}
