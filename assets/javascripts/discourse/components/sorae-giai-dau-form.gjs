import { fn } from "@ember/helper";
import { timeFields } from "../lib/sorae-time";
import { draftForm, scopeFor, clearDraft } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import AwardEditor from "./sorae-award-editor";
import DEditor from "discourse/components/d-editor";
import RulesEditor from "./sorae-rules-editor";

export default class TournamentForm extends Component {
  get draftScope(){return scopeFor(this,this.args.item?.id);}
  @tracked restoredAwards=null;
  @tracked restoredRules=null;
  @tracked restoreVersion=0;
  get editorKeys(){return [this.restoreVersion];}
  get awardConfig(){return this.restoredAwards || this.item.award_categories;}
  get ruleConfig(){return this.restoredRules || this.item.rules_blocks;}
  @action restoreDraft(e){const f=e.detail;this.step=1;if(!this.limited){if(f.mode)this.mode=f.mode;if(f.recording_mode)this.recordingMode=f.recording_mode;if(f.program_kind)this.programKind=f.program_kind;}if(typeof f.rules==="string")this.markdown=f.rules;try{if(f.award_categories_json)this.restoredAwards=JSON.parse(f.award_categories_json);if(f.rules_editor_json){this.restoredRules=JSON.parse(f.rules_editor_json);this.useLegacy=true;}this.restoreVersion++;}catch{ /* malformed draft */ }}
  @tracked mode = "live";
  @tracked recordingMode = "weight";
  get countMode(){return this.recordingMode==="count";}
  get flexibleMode(){return this.recordingMode==="flexible";}
  get weightMode(){return !this.countMode && !this.flexibleMode;}
  @action chooseRecording(e){this.recordingMode=e.target.value;}
  @tracked ruleBusy = false;
  @tracked programKind = "tournament";
  @tracked markdown = "";
  @tracked useLegacy = false;
  @action toggleLegacy() { this.useLegacy = !this.useLegacy; }
  @action changeMarkdown(value) { const text=typeof value==="string"?value:value?.target?.value??value?.value??value?.text;
    if(typeof text==="string")this.markdown=text; }
  @action chooseKind(event) { this.programKind = event.target.value; }
  get competition() { return this.programKind === "tournament"; }
  get eventKind() { return this.programKind === "event"; }
  get dailyKind() { return this.programKind === "daily"; }
  get legacyRules() { return this.useLegacy || this.item.rules_blocks?.length > 0; }
  get savingDisabled() { return this.ruleBusy || this.args.busy; }
  @action setRuleBusy(value) { this.ruleBusy = value; }

  constructor(...args) {
    super(...args);
    this.mode = this.args.item?.mode || "live";
    this.recordingMode = this.args.item?.recording_mode || "weight";
    this.programKind = this.args.item?.program_kind || "tournament";
    this.markdown = this.args.item?.rules || "";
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

  get oneAward() { return this.item.one_award_per_seat !== false; }

  @action chooseMode(event) { this.mode = event.target.value; }

  @tracked reviewRules="";
  @tracked step=1;
  @tracked review=[];
  get steps(){return ["Thông tin chung","Thể thức","Giải thưởng","Hiển thị & điều lệ","Kiểm tra & công bố"].map((label,i)=>({id:i+1,label,current:this.step===i+1}));}
  get firstStep(){return this.step===1;}
  get finalStep(){return this.step===5;}
  @action moveStep(delta,event){
    const form=event.currentTarget.form;
    if(delta>0){
      const bad=[...form.elements].find(el=>el.willValidate&&!el.validity.valid&&Number(el.closest("[data-part]")?.dataset.part)<=this.step);
      if(bad){
        const details=bad.closest("details");
        if(details)details.open=true;
        this.step=Number(bad.closest("[data-part]").dataset.part);
        requestAnimationFrame(()=>bad.reportValidity());
        return;
      }
    }
    this.step=Math.max(1,Math.min(5,this.step+delta));
    if(this.finalStep){
      this.review=[...form.elements].filter(el=>el.name&&!el.disabled&&el.type!=="hidden"&&el.type!=="file"&&(el.value||el.type==="checkbox")).map(el=>({
        label:el.closest("label")?.firstChild?.textContent.trim()||el.closest("label")?.textContent.trim()||el.name,
        value:el.type==="checkbox"?(el.checked?"Có":"Không"):el.selectedOptions?.[0]?.textContent||el.value.replace(/^(\d{4})-(\d\d)-(\d\d)T/,"$3/$2/$1 ")
      }));
      const blocks=form.elements.namedItem("rules_editor_json")?.value;
      this.reviewRules=blocks?JSON.parse(blocks).map(b=>b.type==="image"?"[Ảnh] "+(b.caption||""):b.text).join("\n"):this.markdown;
      const raw=form.elements.namedItem("award_categories_json")?.value;
      if(raw)this.review=this.review.concat(JSON.parse(raw).map(r=>({label:r.title,value:r.prize||"Chưa ghi phần thưởng"})));
    }
    form.scrollIntoView({block:"start"});
  }
  @action cancel(e){
    if(e.currentTarget.form.dataset.soraeDirty!=="true"||window.confirm("Rời biểu mẫu? Hãy kiểm tra trạng thái bản nháp trước khi rời."))this.args.onCancel();
  }
  @action submitStep(e){
    if(!this.finalStep){e.preventDefault();e.currentTarget.querySelector(".st-next")?.click();return;}
    if(!this.savingDisabled)this.args.onSave(e);else e.preventDefault();
  }
  <template>
    <form class="sorae-form st-wizard" data-step={{this.step}} {{draftForm this.draftScope "event-edit" true}} {{on "sorae-restore" this.restoreDraft}} {{on "submit" this.submitStep}}>
      <h2>{{if @item "Chỉnh sửa giải đấu" "Tạo giải đấu mới"}}</h2>
      <ol class="st-steps">{{#each this.steps as |stage|}}<li data-active={{if stage.current "yes" "no"}}>{{stage.id}} {{stage.label}}</li>{{/each}}</ol>
      <div data-part="1">
      {{#if this.limited}}
        <p class="sorae-note">Bạn có thể sửa tên, thông tin hiển thị, giải thưởng và điều lệ có định dạng và ảnh. Thể thức đã khóa không thay đổi.</p>
        {{#if this.canEditSchedule}}
          <p class="sorae-note">Có thể điều chỉnh giờ thi đấu và tổng số ô kể cả sau khi kết thúc. Lượt cân ngoài khoảng thời gian mới không tính giải nhưng vẫn lưu nhật ký. Không giảm số ô dưới vị trí đã có dữ liệu.</p>
        {{else}}
          <p class="sorae-note">Giờ thi đấu và tổng số ô không khả dụng với quyền hiện tại.</p>
        {{/if}}
      {{else}}
      <label>Chế độ tổ chức
        <select name="mode" {{on "change" this.chooseMode}}>
          <option value="live" selected={{this.isLive}}>Giải câu trực tiếp – Chủ hồ điều hành theo số ô</option>
          <option value="registered" selected={{this.isRegistered}}>Giải đăng ký tài khoản – bốc thăm, tổng trọng lượng</option>
        </select>
      </label>
      <p class="sorae-note">{{if this.isLive "Chủ hồ tự cập nhật số suất đã đặt và từng lượt cân. Cần thủ chỉ xem, không cần tài khoản để tham gia." "Cần thủ đăng ký trên Sorae; chủ hồ duyệt, bốc thăm và chấm điểm."}}</p>
      {{/if}}
      {{#if this.isLive}}{{#unless this.limited}}
        <label>Loại chương trình<select name="program_kind" {{on "change" this.chooseKind}}>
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
        <label>Bắt đầu (giờ Việt Nam)
          <input type="datetime-local" {{timeFields}} name="starts_at" value={{this.item.starts_at}} required />
        </label>
        <label>Kết thúc (giờ Việt Nam)
          <input type="datetime-local" {{timeFields}} name="ends_at" value={{this.item.ends_at}} required />
        </label>
        {{/if}}
      </div>
      <label>Lệ phí / Giá ca câu (tùy chọn)
        <textarea name="fee_text" rows="3" maxlength="2000" placeholder="1 ca 5 giờ / 400k&#10;2 ca 10 giờ / 600k">{{this.fee}}</textarea>
      </label>
      </div><div data-part="2">
      {{#if this.isLive}}
        {{#unless this.limited}}<label>Cách ghi nhận cá<select name="recording_mode" {{on "change" this.chooseRecording}}>
          <option value="weight" selected={{this.weightMode}}>Bắt buộc cân từng con (như bản cũ)</option>
          <option value="count" selected={{this.countMode}}>Chỉ đếm số lượng, không cân</option>
          <option value="flexible" selected={{this.flexibleMode}}>Kết hợp: có thể báo cá chưa cân</option>
        </select></label>
        {{#if this.countMode}}<p class="sorae-note">Chỉ chọn hạng mục không cần cân (nhiều cá, đầu/cuối, tùy chỉnh). Bỏ hạng mục theo trọng lượng nếu có.</p>{{/if}}
        {{#if this.flexibleMode}}<p class="sorae-note">Cá chưa cân chỉ đủ điều kiện cho hạng mục không yêu cầu trọng lượng. Có thể đính chính để bổ sung cân sau.</p>{{/if}}{{/unless}}
        <details><summary>Thiết lập nâng cao</summary><label>Cảnh báo hết ca trước (phút)
          <input type="number" min="1" max="180" name="seat_warning_minutes" value={{if this.item.seat_warning_minutes this.item.seat_warning_minutes 30}} required />
        </label></details>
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

        {{#unless this.limited}}
        <label class="sorae-checkbox"><input name="one_award_per_seat" type="checkbox" value="true" checked={{this.oneAward}} /> Mỗi ô chỉ nhận một giải (theo ưu tiên hạng mục; mặc định cá to → cá nhỏ → nhiều cá → tổng trọng lượng → cá lên đầu → cá lên cuối → gần mục tiêu → thủ công)</label>
        <label class="sorae-checkbox"><input name="photo_required" type="checkbox" value="true" checked={{this.item.photo_required}} /> Bắt buộc có ảnh xác nhận mỗi lần báo cá</label>
        {{/unless}}
        <p class="sorae-note">Cá có cân báo từng con. Cá không cân có thể báo nhiều con cùng lúc. Hạng mục có thể đặt ngưỡng cân riêng; để trống sẽ theo ngưỡng chung.</p>
        {{/if}}
      {{else}}
        <p class="sorae-note">Xếp hạng theo tổng trọng lượng cá (gram), sau đó theo số cá; bằng cả hai chỉ số thì đồng hạng.</p>
      {{/if}}
      </div><div data-part="3">
      {{#if this.isLive}}{{#if this.competition}}
        {{#each this.editorKeys key="@identity" as |version|}}<AwardEditor @categories={{this.awardConfig}} @locked={{this.limited}} />{{/each}}
      {{/if}}<p>Thiết lập Rung và quà tặng trong trang điều hành sau khi tạo giải.</p>{{/if}}
      <label>Thông tin giải thưởng khác
        <textarea name="prizes" rows="4" maxlength="5000">{{this.item.prizes}}</textarea>
      </label>
      </div><div data-part="4">
      {{#unless @item}}<label>Quyền xem<select name="initial_visibility"><option value="">Theo cấu hình gần nhất hoặc mặc định của hồ</option><option value="public">Công khai</option><option value="link">Chỉ người có liên kết</option><option value="private">Chỉ quản lý</option></select></label>{{/unless}}
      <p>Tùy chỉnh từng mục trong Quyền riêng tư sau khi lưu. Chọn chế độ trình chiếu trên thiết bị TV.</p>
      {{#unless this.item.rules_blocks.length}}<button class="btn" type="button" {{on "click" this.toggleLegacy}} disabled={{this.ruleBusy}}>{{if this.useLegacy "Dùng trình soạn Discourse" "Dùng trình soạn ảnh và màu chữ"}}</button>{{/unless}}
      {{#if this.legacyRules}}
        {{#each this.editorKeys key="@identity" as |version|}}<RulesEditor @plain={{this.markdown}} @blocks={{this.ruleConfig}} @onBusy={{this.setRuleBusy}} />{{/each}}
      {{else}}
        <section class="sorae-native-rules">
          <h3>Điều lệ / nội dung chương trình</h3>
          <DEditor @value={{this.markdown}} @change={{this.changeMarkdown}} />
          <input type="hidden" name="rules" value={{this.markdown}} />
          <input type="hidden" name="rules_markdown" value="true" />
        </section>
      {{/if}}
      </div><div data-part="5">
      {{#each this.review as |row|}}<div class="st-pair"><span>{{row.label}}</span><b>{{row.value}}</b></div>{{/each}}
      {{#if this.reviewRules}}<p class="sl-pre">{{this.reviewRules}}</p>{{/if}}
      <p class="sorae-note">Lệ phí chỉ là thông tin; plugin chưa xử lý thanh toán. Thể thức tính điểm được khóa khi bắt đầu. Có thể sửa thông tin hiển thị khi đang thi đấu và sau khi kết thúc. Đường dẫn đã chia sẻ không đổi.</p>
      </div>
      <div class="sorae-actions st-footer">
        {{#unless this.firstStep}}<button type="button" class="btn" {{on "click" (fn this.moveStep -1)}}>Trước</button>{{/unless}}
        {{#unless this.finalStep}}<button class="btn btn-primary st-next" type="button" {{on "click" (fn this.moveStep 1)}}>Tiếp tục</button>{{else}}
        <button type="submit" class="btn btn-primary" disabled={{this.savingDisabled}}>{{if @item "Lưu thay đổi" "Công bố giải đấu"}}</button>{{/unless}}
        <button type="button" class="btn" {{on "click" this.cancel}} disabled={{@busy}}>Hủy</button>
      </div>
    </form>
  </template>
}
