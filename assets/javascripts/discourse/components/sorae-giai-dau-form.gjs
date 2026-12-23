import { draftForm, scopeFor, clearDraft } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import AwardEditor from "./sorae-award-editor";
import NativeEditor from "./sorae-native-editor";
import RulesContent from "./sorae-rules-content";

export default class TournamentForm extends Component {
  get draftScope(){return scopeFor(this,this.args.item?.id);}
  @tracked restoredAwards=null;
  @tracked restoreVersion=0;
  get editorKeys(){return [this.restoreVersion];}
  get awardConfig(){return this.restoredAwards || this.item.award_categories;}
  @action restoreDraft(e){
    const f=e.detail;
    if(!this.limited){if(f.mode)this.mode=f.mode;if(f.recording_mode)this.recordingMode=f.recording_mode;if(f.program_kind)this.programKind=f.program_kind;}
    if(typeof f.rules==="string")this.markdown=this.legacyRules&&f.rules_markdown!=="true"?this.legacyMarkdown(this.item.rules_blocks):f.rules;
    if(typeof f.prizes==="string")this.prizes=f.prizes;
    this.rulesEdited=f.rules_markdown==="true";
    this.prizesEdited=f.prizes_markdown==="true";
    if(typeof f.one_award_per_seat==="string")this.oneAwardChoice=f.one_award_per_seat!=="false";
    else if(typeof f.one_award_per_seat==="boolean")this.oneAwardChoice=f.one_award_per_seat;
    try{if(f.award_categories_json)this.restoredAwards=JSON.parse(f.award_categories_json);if(f.rules_editor_json){const blocks=JSON.parse(f.rules_editor_json);this.markdown=this.legacyMarkdown(blocks);this.rulesEdited=true;}this.restoreVersion++;}catch{ /* malformed draft */ }
  }
  @tracked mode = "live";
  @tracked recordingMode = "flexible";
  get countMode(){return this.recordingMode==="count";}
  get flexibleMode(){return this.recordingMode==="flexible";}
  get weightMode(){return !this.countMode && !this.flexibleMode;}
  @action chooseRecording(e){this.recordingMode=e.target.value;}
  @tracked rulesBusy = false;
  @tracked prizesBusy = false;
  @tracked rulesEdited = false;
  @tracked prizesEdited = false;
  @tracked prizes = "";
  @tracked oneAwardChoice = true;
  @tracked programKind = "tournament";
  @tracked markdown = "";
  @action changeMarkdown(value) { if(this.markdown!==value){this.markdown=value;this.rulesEdited=true;} }
  @action changePrizes(value) { if(this.prizes!==value){this.prizes=value;this.prizesEdited=true;} }
  @action setOneAward(e){this.oneAwardChoice=e.target.value==="true";}
  get singleAward(){return this.oneAwardChoice;}
  get multipleAwards(){return !this.oneAwardChoice;}
  get legacyRules(){return this.item.rules_blocks?.length>0;}
  get keepLegacy(){return this.legacyRules&&!this.rulesEdited;}
  get rulesMarkdownFlag(){return this.keepLegacy?"false":(!this.args.item||this.rulesEdited||this.item.rules_markdown?"true":"false");}
  get rulesValue(){return this.keepLegacy?this.item.rules:this.markdown;}
  get prizesMarkdownFlag(){return !this.args.item||this.prizesEdited||this.item.prizes_markdown?"true":"false";}
  legacyMarkdown(blocks) {
    return (blocks||[]).map(b=>{
      if(b.type==="image"){const url=b.url||this.item.rules_blocks?.find(x=>x.media_id===b.media_id)?.url;return url ? `![${(b.caption||"Ảnh điều lệ").replace(/[\[\]\n]/g," ")}](${url})` : "";}
      let value=b.text||"";
      if(b.bold)value="**"+value+"**";
      if(b.italic)value="*"+value+"*";
      if(b.size==="headline")value="## "+value;
      return value;
    }).filter(Boolean).join("\n\n");
  }
  @action chooseKind(event) { this.programKind = event.target.value; }
  get competition() { return !this.isLive || this.programKind === "tournament"; }
  get eventKind() { return this.programKind === "event"; }
  get dailyKind() { return this.programKind === "daily"; }
  get savingDisabled() { return this.rulesBusy || this.prizesBusy || this.args.busy; }
  @action submitForm(e){if(this.savingDisabled){e.preventDefault();return;}this.args.onSave(e);}
  @action revealAdvanced(e){const detail=e.target.closest("details");if(detail)detail.open=true;}
  @action setRuleBusy(value) { this.rulesBusy = value; }
  @action setPrizesBusy(value) { this.prizesBusy = value; }

  constructor(...args) {
    super(...args);
    this.mode = this.args.item?.mode || "live";
    this.recordingMode = this.args.item ? (this.args.item.recording_mode || "weight") : "flexible";
    this.programKind = this.args.item?.program_kind || "tournament";
    this.markdown = this.legacyRules ? this.legacyMarkdown(this.item.rules_blocks) : (this.item.rules || "");
    this.prizes = this.item.prizes || "";
    this.oneAwardChoice = this.item.one_award_per_seat !== false;
  }

  get item() {
    return this.args.item || {};
  }

  get limited() { return Boolean(this.args.item && !this.args.item.can_edit_full); }
  get canEditSchedule() { return !this.args.item || this.args.item.can_edit_schedule || this.args.item.can_edit_full; }

  get isLive() { return this.mode === "live"; }
  get isRegistered() { return !this.isLive; }

  get fee() {
    return this.item.fee_text ?? (this.item.fee_vnd ? this.item.fee_vnd.toLocaleString("vi-VN") + " đ/người" : "");
  }


  @action chooseMode(event) { this.mode = event.target.value; }

  <template>
    <form class="sorae-form sorae-one-page-form" {{draftForm this.draftScope "event-edit" true}} {{on "sorae-restore" this.restoreDraft}} {{on "submit" this.submitForm}}>
      <h2>{{if @item "Chỉnh sửa giải đấu" "Tạo giải đấu mới"}}</h2>
      <section class="sorae-create-section"><h3>Thông tin chung</h3>
      {{#if this.limited}}
        <p class="sorae-note">Bạn có thể sửa tên, thông tin hiển thị, giải thưởng và điều lệ có định dạng và ảnh. Thể thức đã khóa không thay đổi.</p>
        {{#if this.canEditSchedule}}
          <p class="sorae-note">Có thể điều chỉnh giờ thi đấu và tổng số ô kể cả sau khi kết thúc. Lượt cân ngoài khoảng thời gian mới không tính giải nhưng vẫn lưu nhật ký. Không giảm số ô dưới vị trí đã có dữ liệu.</p>
        {{else}}
          <p class="sorae-note">Giờ thi đấu và tổng số ô không khả dụng với quyền hiện tại.</p>
        {{/if}}
      {{else}}
      <label>Chế độ tổ chức
        <select name="mode" disabled={{this.prizesBusy}} {{on "change" this.chooseMode}}>
          <option value="live" selected={{this.isLive}}>Giải câu trực tiếp – Chủ hồ điều hành theo số ô</option>
          <option value="registered" selected={{this.isRegistered}}>Giải đăng ký tài khoản – bốc thăm, tổng trọng lượng</option>
        </select>
      </label>
      <p class="sorae-note">{{if this.isLive "Chủ hồ tự cập nhật số suất đã đặt và từng lượt cân. Cần thủ chỉ xem, không cần tài khoản để tham gia." "Cần thủ đăng ký trên Sorae; chủ hồ duyệt, bốc thăm và chấm điểm."}}</p>
      {{/if}}
      {{#if this.isLive}}{{#unless this.limited}}
        <label>Loại chương trình<select name="program_kind" disabled={{this.prizesBusy}} {{on "change" this.chooseKind}}>
          <option value="tournament" selected={{this.competition}}>Giải đấu có xếp hạng</option>
          <option value="event" selected={{this.eventKind}}>Sự kiện Rung / tặng quà</option>
          <option value="daily" selected={{this.dailyKind}}>Quản lý hồ theo ngày</option>
        </select></label>
      {{/unless}}{{/if}}
      <label>Tên giải / chương trình
        <input name="title" value={{this.item.title}} required maxlength="140" placeholder="Ví dụ: Săn chép – Cá to cá nhỏ" />
      </label>
      <div class="sorae-form-grid">
        <label>Tên hồ câu<input name="pond_name" value={{this.item.pond_name}} required maxlength="140" placeholder="Ví dụ: Hồ câu Chí Kiên" /></label>
        <label>Địa chỉ hồ câu<input name="address" value={{this.item.address}} required maxlength="250" /></label>
        <label>Hình thức câu
          <input name="fishing_type" value={{this.item.fishing_type}} required maxlength="80" placeholder="Câu đài, câu lure, ..." />
        </label>
        {{#if this.canEditSchedule}}
        <label>{{if this.isLive "Tổng số ô câu" "Số cần thủ tối đa"}}
          <input type="number" name="capacity" min="1" max="500" step="1" value={{this.item.capacity}} required />
        </label>
        {{/if}}
      </div>
      </section>
      <section class="sorae-create-section"><h3>Thời gian và giá ca</h3>
      {{#if this.canEditSchedule}}<div class="sorae-form-grid">
        <label>Bắt đầu (giờ Việt Nam)
          <input type="datetime-local" name="starts_at" value={{this.item.starts_at}} required />
        </label>
        <label>Kết thúc (giờ Việt Nam)
          <input type="datetime-local" name="ends_at" value={{this.item.ends_at}} required />
        </label>
      </div>{{/if}}
      <label>Lệ phí / Giá ca câu (tùy chọn)
        <textarea name="fee_text" rows="3" maxlength="2000" placeholder="1 ca 5 giờ / 400k&#10;2 ca 10 giờ / 600k">{{this.fee}}</textarea>
      </label>
      </section>
      {{#if this.isLive}}
        <section class="sorae-create-section"><h3>Cách ghi nhận cá</h3>
        {{#unless this.limited}}<label>Cách ghi nhận cá<select name="recording_mode" {{on "change" this.chooseRecording}}>
          <option value="weight" selected={{this.weightMode}}>Bắt buộc cân từng con (như bản cũ)</option>
          <option value="count" selected={{this.countMode}}>Chỉ đếm số lượng, không cân</option>
          <option value="flexible" selected={{this.flexibleMode}}>Kết hợp: có thể báo cá chưa cân</option>
        </select></label>
        {{#if this.countMode}}<p class="sorae-note">Chỉ chọn hạng mục không cần cân (nhiều cá, đầu/cuối, tùy chỉnh). Bỏ hạng mục theo trọng lượng nếu có.</p>{{/if}}
        {{#if this.flexibleMode}}<p class="sorae-note">Cá chưa cân chỉ đủ điều kiện cho hạng mục không yêu cầu trọng lượng. Có thể đính chính để bổ sung cân sau.</p>{{/if}}{{/unless}}
        <details class="sorae-create-advanced" {{on "invalid" this.revealAdvanced capture=true}}><summary>Thiết lập nâng cao</summary>
        <label>Cảnh báo hết ca trước (phút)
          <input type="number" min="1" max="180" name="seat_warning_minutes" value={{if this.item.seat_warning_minutes this.item.seat_warning_minutes 30}} required />
        </label>
        {{#if this.competition}}
        <div class="sorae-form-grid">
          {{#unless this.limited}}
          <label>Loại cá tính giải (để trống = mọi loại)
            <input name="qualifying_species" maxlength="80" value={{this.item.qualifying_species}} placeholder="Ví dụ: Cá chép" />
          </label>
          <label>Trọng lượng tối thiểu (kg, 0 = không giới hạn)
            <input name="min_weight_kg" type="number" min="0" max="1000" step="0.001" disabled={{this.countMode}} value={{if this.countMode "0" (if this.item.min_weight_kg this.item.min_weight_kg "0")}} />
          </label>
          {{/unless}}
        </div>
        {{/if}}
        {{#unless this.limited}}<label class="sorae-checkbox"><input name="photo_required" type="checkbox" value="true" checked={{this.item.photo_required}} /> Bắt buộc có ảnh xác nhận mỗi lần báo cá</label>{{/unless}}
        </details></section>
        {{#if this.competition}}<section class="sorae-create-section"><h3>Giải thưởng</h3>
        {{#unless this.limited}}<label>Quy tắc nhận giải
          <select name="one_award_per_seat" {{on "change" this.setOneAward}}>
            <option value="true" selected={{this.singleAward}}>Mỗi ô chỉ nhận một giải chính</option>
            <option value="false" selected={{this.multipleAwards}}>Một ô có thể nhận nhiều giải</option>
          </select>
        </label><p class="sorae-note">Nếu mỗi ô chỉ nhận một giải chính, xét theo thứ tự ưu tiên dưới đây. Rung và quà tặng xét riêng.</p>{{/unless}}
        {{#each this.editorKeys key="@identity" as |version|}}<AwardEditor @categories={{this.awardConfig}} @locked={{this.limited}} />{{/each}}
        <p class="sorae-note">Cá có cân báo từng con. Cá không cân có thể báo nhiều con cùng lúc. Hạng mục có thể đặt ngưỡng cân riêng; để trống sẽ theo ngưỡng chung.</p>
        </section>{{/if}}
        <p class="sorae-note">Thiết lập Rung và quà tặng trong trang điều hành sau khi lưu.</p>
      {{else}}
        <p class="sorae-note">Xếp hạng theo tổng trọng lượng cá (gram), sau đó theo số cá; bằng cả hai chỉ số thì đồng hạng.</p>
      {{/if}}
      <section class="sorae-create-section">
        <h3>Điều lệ và nội dung hiển thị</h3>
        {{#if this.keepLegacy}}<details><summary>Điều lệ cũ (giữ nguyên định dạng và ảnh nếu không sửa)</summary><RulesContent @blocks={{this.item.rules_blocks}} @plain={{this.item.rules}} /></details>{{/if}}
        {{#each this.editorKeys key="@identity" as |version|}}
          <NativeEditor @title="Điều lệ / nội dung chương trình" @value={{this.markdown}} @onChange={{this.changeMarkdown}} @onBusy={{this.setRuleBusy}} @disabled={{@busy}} @maxLength={{10000}} />
          {{#if this.competition}}
            <NativeEditor @title="Thông tin giải thưởng khác" @name="prizes" @value={{this.prizes}} @onChange={{this.changePrizes}} @onBusy={{this.setPrizesBusy}} @disabled={{@busy}} @maxLength={{5000}} />
            <input type="hidden" name="prizes_markdown" value={{this.prizesMarkdownFlag}} />
          {{else}}
            <input type="hidden" name="prizes" value={{this.prizes}} />
            <input type="hidden" name="prizes_markdown" value={{this.prizesMarkdownFlag}} />
          {{/if}}
        {{/each}}
        <input type="hidden" name="rules" value={{this.rulesValue}} />
        <input type="hidden" name="rules_markdown" value={{this.rulesMarkdownFlag}} />
      </section>
      <p class="sorae-note">Lệ phí chỉ là thông tin; plugin chưa xử lý thanh toán. Thể thức tính điểm được khóa khi bắt đầu. Có thể sửa thông tin hiển thị khi đang thi đấu và sau khi kết thúc. Đường dẫn đã chia sẻ không đổi.</p>
      <div class="sorae-actions">
        <button type="submit" class="btn btn-primary" disabled={{this.savingDisabled}}>{{if @item "Lưu thay đổi" "Công bố giải đấu"}}</button>
        <button type="button" class="btn" {{on "click" @onCancel}} disabled={{this.savingDisabled}}>Quay lại</button>
      </div>
    </form>
  </template>
}
