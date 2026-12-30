import DateTime from "./sorae-datetime";
import { draftForm, scopeFor, clearDraft } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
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
    if(this.canEditSchedule){
      if(typeof f.starts_at==="string")this.scheduleStart=f.starts_at;
      if(typeof f.ends_at==="string")this.scheduleEnd=f.ends_at;
    }
    if(!this.limited){if(f.mode)this.mode=f.mode;if(f.program_kind)this.programKind=f.program_kind;}
    if(this.canEditScoring&&f.recording_mode)this.recordingMode=f.recording_mode;
    if(typeof f.rules==="string")this.markdown=this.legacyRules&&f.rules_markdown!=="true"?this.legacyMarkdown(this.item.rules_blocks):f.rules;
    if(typeof f.prizes==="string")this.prizes=f.prizes;
    this.rulesEdited=this.markdown!==(this.legacyRules?this.legacyMarkdown(this.item.rules_blocks):(this.item.rules||""));
    this.prizesEdited=this.prizes!==(this.item.prizes||"");
    if(typeof f.seat_warning_minutes==="string")this.warningMinutes=f.seat_warning_minutes;
    if(typeof f.one_award_per_seat==="string")this.oneAwardChoice=f.one_award_per_seat!=="false";
    else if(typeof f.one_award_per_seat==="boolean")this.oneAwardChoice=f.one_award_per_seat;
    try{if(f.award_categories_json)this.restoredAwards=JSON.parse(f.award_categories_json);if(f.rules_editor_json){const blocks=JSON.parse(f.rules_editor_json);this.markdown=this.legacyMarkdown(blocks);this.rulesEdited=true;}this.restoreVersion++;}catch{ /* malformed draft */ }
  }
  @tracked scheduleStart="";
  @tracked scheduleEnd="";
  @action setSchedule(field,e){this[field]=e.target.value;}
  get startShortcuts(){return ["06:00","07:00","12:00","16:00","18:00"];}
  get endShortcuts(){return ["11:00","17:00","21:00"];}
  get noStartDate(){return !this.scheduleStart.slice(0,10);}
  get noEndDate(){return !this.scheduleEnd.slice(0,10);}
  @action setSchedulePreset(field,clock){
    const date=this[field].slice(0,10);
    if(date)this[field]=date+"T"+clock;
  }
  get scheduleDuration(){
    if(!this.scheduleStart||!this.scheduleEnd)return "";
    const delta=(Date.parse(this.scheduleEnd+"+07:00")-Date.parse(this.scheduleStart+"+07:00"))/60000;
    if(!Number.isFinite(delta))return "";
    if(delta<=0)return "Giờ kết thúc phải sau giờ bắt đầu.";
    const hours=Math.floor(delta/60),minutes=delta%60;
    return "Thời lượng: "+[hours?hours+" giờ":"",minutes?minutes+" phút":""].filter(Boolean).join(" ");
  }
  get modeLabel(){return this.isLive?"Trực tiếp – quản lý theo ô câu":"Đăng ký tài khoản – bốc thăm";}
  get kindLabel(){return this.kinds.find(k=>k.checked)?.title||"Giải đấu";}
  get isEditing(){return Boolean(this.args.item);}
  get showPrivacyNote(){return !this.isEditing||this.item.can_manage_privacy===true;}
  @tracked mode = "live";
  @tracked recordingMode = "flexible";
  get countMode(){return this.recordingMode==="count";}
  get flexibleMode(){return this.recordingMode==="flexible";}
  get weightMode(){return !this.countMode && !this.flexibleMode;}
  @action chooseRecording(e){if(e.target.type!=="radio"||e.target.checked)this.recordingMode=e.target.value;}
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
  @action setOneAward(e){if(e.target.type!=="radio"||e.target.checked)this.oneAwardChoice=e.target.value==="true";}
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
  @action chooseKind(event) { if(event.target.type!=="radio"||event.target.checked)this.programKind = event.target.value; }
  get pageTitle(){const kind=!this.isLive||this.competition?"giải đấu":this.eventKind?"sự kiện":"chương trình câu";return this.args.item?"Chỉnh sửa "+kind:"Tạo "+kind+" mới";}
  get submitTitle(){return this.args.item?"Lưu & cập nhật":this.competition?"Công bố giải đấu":"Công bố chương trình";}
  @tracked warningMinutes="30";
  @action setWarning(e){this.warningMinutes=e.target.value;}
  get warningChoices(){return [10,15,30,60].map(n=>({n,active:Number(this.warningMinutes)===n}));}
  @action quickWarning(n,e){const input=e.currentTarget.closest("form")?.elements.namedItem("seat_warning_minutes");if(input){input.value=String(n);input.dispatchEvent(new Event("input",{bubbles:true}));}}
  get kinds(){return [{value:"tournament",icon:"🏆",title:"Giải đấu",desc:"Thi đấu, xếp hạng và trao giải"},{value:"event",icon:"🎁",title:"Sự kiện",desc:"Rung, tặng quà, không xếp hạng"},{value:"daily",icon:"🐟",title:"Câu thường ngày",desc:"Quản lý ô câu và ca câu"}].map(k=>({...k,checked:this.programKind===k.value}));}
  get recordingChoices(){return [{value:"flexible",title:"Kết hợp báo cá và cân cá",desc:"Có thể báo cá chưa cân"},{value:"weight",title:"Bắt buộc cân cá",desc:"Cân từng con"},{value:"count",title:"Chỉ đếm số lượng cá",desc:"Không cần cân"}].map(k=>({...k,checked:this.recordingMode===k.value}));}
  get competition() { return !this.isLive || this.programKind === "tournament"; }
  get eventKind() { return this.programKind === "event"; }
  get dailyKind() { return this.programKind === "daily"; }
  get savingDisabled() { return this.rulesBusy || this.prizesBusy || this.args.busy; }
  @action submitForm(e){if(this.savingDisabled){e.preventDefault();return;}this.args.onSave(e,{
    rules: this.rulesValue, rules_markdown:this.rulesMarkdownFlag, prizes:this.prizes, prizes_markdown:this.prizesMarkdownFlag,
    omitRules: Boolean(this.args.item&&!this.rulesEdited), omitPrizes:Boolean(this.args.item&&!this.prizesEdited)
  });}
  @action setRuleBusy(value) { this.rulesBusy = value; }
  @action setPrizesBusy(value) { this.prizesBusy = value; }

  constructor(...args) {
    super(...args);
    this.mode = this.args.item?.mode || "live";
    this.scheduleStart=typeof this.item.starts_at==="string"?this.item.starts_at:"";
    this.scheduleEnd=typeof this.item.ends_at==="string"?this.item.ends_at:"";
    this.recordingMode = this.args.item ? (this.args.item.recording_mode || "weight") : "flexible";
    this.programKind = this.args.item?.program_kind || "tournament";
    this.markdown = this.legacyRules ? this.legacyMarkdown(this.item.rules_blocks) : (this.item.rules || "");
    this.prizes = this.item.prizes || "";
    this.oneAwardChoice = this.item.one_award_per_seat !== false;
    this.warningMinutes=String(this.item.seat_warning_minutes || 30);
  }

  get item() {
    return this.args.item || (this.args.pond?{pond_name:this.args.pond.name,address:this.args.pond.address,capacity:this.args.pond.capacity}:{});
  }

  get limited() { return Boolean(this.args.item && !this.args.item.can_edit_full); }
  get canEditScoring(){return !this.limited || this.item.can_edit_scoring === true;}
  get awardLocked(){return !this.canEditScoring;}
  get canEditSchedule() { return !this.args.item || this.args.item.can_edit_schedule || this.args.item.can_edit_full; }

  get isLive() { return this.mode === "live"; }
  get isRegistered() { return !this.isLive; }

  get fee() {
    return this.item.fee_text ?? (this.item.fee_vnd ? this.item.fee_vnd.toLocaleString("vi-VN") + " đ/người" : "");
  }


  @action chooseMode(event) { this.mode = event.target.value; }

  <template>
    <form class={{if this.isEditing "sorae-form sorae-one-page-form sorae-edit-compact" "sorae-form sorae-one-page-form"}} {{draftForm this.draftScope "event-edit" true}} {{on "sorae-restore" this.restoreDraft}} {{on "submit" this.submitForm}}>
      <h2 class="sorae-create-title">{{this.pageTitle}}</h2>
      <section class="sorae-create-section sorae-create-general">
      {{#if this.limited}}
        <div class="sorae-form-grid sorae-locked-mode">
          <label>Chế độ tổ chức<span class="sorae-readonly-field">{{this.modeLabel}}</span></label>
          {{#if this.isLive}}<label>Loại chương trình<span class="sorae-readonly-field">{{this.kindLabel}}</span></label>{{/if}}
        </div>
        <small class="sorae-note">Giữ nguyên chế độ và loại chương trình để bảo toàn dữ liệu đã ghi nhận.</small>
      {{else}}
      <label>Chế độ tổ chức
        <select name="mode" disabled={{this.prizesBusy}} {{on "change" this.chooseMode}}>
          <option value="live" selected={{this.isLive}}>Trực tiếp – quản lý theo ô câu</option>
          <option value="registered" selected={{this.isRegistered}}>Đăng ký tài khoản – bốc thăm</option>
        </select>
      </label>
      {{/if}}
      {{#if this.isLive}}{{#unless this.limited}}
        <fieldset class="sorae-choice-field"><legend>Loại chương trình</legend>
          <div class="sorae-kind-choices">{{#each this.kinds as |kind|}}
            <label class="sorae-choice" data-selected={{kind.checked}}><input type="radio" name="program_kind" value={{kind.value}} checked={{kind.checked}} disabled={{this.prizesBusy}} {{on "change" this.chooseKind}} /><span class="sorae-choice-icon" aria-hidden="true">{{kind.icon}}</span><span class="sorae-choice-text"><strong>{{kind.title}}</strong><small>{{kind.desc}}</small></span></label>
          {{/each}}</div>
        </fieldset>
      {{/unless}}{{/if}}
      <h3>Thông tin chung</h3>
      <label>{{if this.competition "Tên giải đấu" "Tên chương trình"}} *
        <input name="title" value={{this.item.title}} required maxlength="140" placeholder="Ví dụ: Săn chép – Cá to cá nhỏ" />
      </label>
      <div class="sorae-form-grid">
        <label>Tên hồ câu *<input name="pond_name" value={{this.item.pond_name}} readonly={{@pond}} required maxlength="140" placeholder="Ví dụ: Hồ câu Chí Kiên" /></label>
        <label>Địa chỉ hồ câu *<input name="address" value={{this.item.address}} readonly={{@pond}} required maxlength="250" /></label>
        <label>Hình thức câu *
          <input name="fishing_type" value={{this.item.fishing_type}} required maxlength="80" placeholder="Câu đài, câu lure, ..." />
        </label>
        {{#if this.canEditSchedule}}
        <label>{{if this.isLive "Tổng số ô câu" "Số cần thủ tối đa"}} *
          <input type="number" name="capacity" min="1" max="500" step="1" value={{this.item.capacity}} readonly={{@pond}} required />
          {{#if this.limited}}<small>Không giảm dưới số ô đã có dữ liệu.</small>{{/if}}
        </label>
        {{/if}}
      </div>
      </section>
      <section class="sorae-create-section"><h3>Thời gian và giá ca</h3>
      {{#if this.canEditSchedule}}<div class="sorae-form-grid">
        <div class="sorae-schedule-field">
          <label>Bắt đầu (giờ Việt Nam)
            <DateTime @name="starts_at" @value={{this.scheduleStart}} @required={{true}} @onChange={{fn this.setSchedule "scheduleStart"}} />
          </label>
          <div class="sorae-schedule-shortcuts">{{#each this.startShortcuts as |clock|}}<button type="button" class="btn btn-small" data-draft-change="true" disabled={{this.noStartDate}} {{on "click" (fn this.setSchedulePreset "scheduleStart" clock)}}>{{clock}}</button>{{/each}}</div>
        </div>
        <div class="sorae-schedule-field">
          <label>Kết thúc (giờ Việt Nam)
            <DateTime @name="ends_at" @value={{this.scheduleEnd}} @required={{true}} @onChange={{fn this.setSchedule "scheduleEnd"}} />
          </label>
          <div class="sorae-schedule-shortcuts">{{#each this.endShortcuts as |clock|}}<button type="button" class="btn btn-small" data-draft-change="true" disabled={{this.noEndDate}} {{on "click" (fn this.setSchedulePreset "scheduleEnd" clock)}}>{{clock}}</button>{{/each}}</div>
        </div>
      </div>
      {{#if this.scheduleDuration}}<small class="sorae-schedule-duration">{{this.scheduleDuration}}</small>{{/if}}
      {{#if this.limited}}<small class="sorae-note">Đổi giờ thi đấu có thể thay đổi cá tính giải; nhật ký cá vẫn được giữ.</small>{{/if}}
      {{else}}<small class="sorae-note">Không thể sửa giờ thi đấu và số ô ở trạng thái hiện tại.</small>{{/if}}
      <label>Lệ phí / Giá ca câu (tùy chọn)
        <textarea name="fee_text" rows="3" maxlength="2000" placeholder="1 ca 5 giờ / 400k&#10;2 ca 10 giờ / 600k">{{this.fee}}</textarea>
      </label>
      </section>
      {{#if this.isLive}}
        <section class="sorae-create-section"><h3>Cách ghi nhận cá</h3>
        {{#if this.canEditScoring}}
          <fieldset class="sorae-choice-field sorae-recording-choices"><legend class="sorae-sr-only">Cách ghi nhận cá</legend>
            {{#each this.recordingChoices as |choice|}}<label class="sorae-choice" data-selected={{choice.checked}}><input type="radio" name="recording_mode" value={{choice.value}} checked={{choice.checked}} {{on "change" this.chooseRecording}} /><span class="sorae-choice-text"><strong>{{choice.title}}</strong><small>{{choice.desc}}</small></span></label>{{/each}}
          </fieldset>
          {{#if this.countMode}}<p class="sorae-note">Chỉ chọn hạng mục không yêu cầu cân.</p>{{/if}}
          {{#if this.competition}}
            <h4>Điều kiện tính giải</h4>
            <div class="sorae-form-grid">
              <label>Loại cá tính giải<input name="qualifying_species" maxlength="80" value={{this.item.qualifying_species}} placeholder="Ví dụ: Cá chép, Cá trắm đen" /><small>Để trống = mọi loại. Tách các loại bằng dấu phẩy.</small></label>
              <label>Trọng lượng tối thiểu <span class="sorae-unit-field"><input name="min_weight_kg" type="number" min="0" max="1000" step="0.001" disabled={{this.countMode}} value={{if this.countMode "0" (if this.item.min_weight_kg this.item.min_weight_kg "0")}} /><span>kg</span></span><small>0 = không giới hạn.</small></label>
            </div>
          {{/if}}
        {{else}}<p class="sorae-note">Đã công bố kết quả. Mở lại tổng kết nếu cần sửa thể thức.</p>{{/if}}
        <h4>Quản lý ca câu</h4>
        <label>Cảnh báo trước khi hết ca <span class="sorae-unit-field"><input type="number" min="1" max="180" name="seat_warning_minutes" value={{this.warningMinutes}} required {{on "input" this.setWarning}} /><span>phút</span></span></label>
        <div class="sorae-warning-choices">{{#each this.warningChoices as |choice|}}<button type="button" class="btn" aria-pressed={{choice.active}} {{on "click" (fn this.quickWarning choice.n)}}>{{choice.n}} phút</button>{{/each}}</div>
        {{#if this.canEditScoring}}<label class="sorae-checkbox"><input name="photo_required" type="checkbox" value="true" checked={{this.item.photo_required}} /> Bắt buộc có ảnh khi báo cá</label>{{/if}}
        </section>
        {{#if this.competition}}<section class="sorae-create-section"><h3>Giải thưởng</h3>
        {{#if this.canEditScoring}}<fieldset class="sorae-choice-field sorae-recording-choices"><legend>Quy tắc nhận giải</legend>
          <label class="sorae-choice" data-selected={{this.singleAward}}><input type="radio" name="one_award_per_seat" value="true" checked={{this.singleAward}} {{on "change" this.setOneAward}} />Mỗi lượt câu chỉ nhận một giải chính</label>
          <label class="sorae-choice" data-selected={{this.multipleAwards}}><input type="radio" name="one_award_per_seat" value="false" checked={{this.multipleAwards}} {{on "change" this.setOneAward}} />Một ô có thể nhận nhiều giải</label>
        </fieldset>{{/if}}
        {{#each this.editorKeys key="@identity" as |version|}}<AwardEditor @categories={{this.awardConfig}} @locked={{this.awardLocked}} @singleAward={{this.singleAward}} />{{/each}}
        <p class="sorae-note">Rung và quà tặng xét riêng.</p>
        </section>{{/if}}
      {{else}}
        <p class="sorae-note">Xếp hạng theo tổng trọng lượng cá (gram), sau đó theo số cá; bằng cả hai chỉ số thì đồng hạng.</p>
      {{/if}}
      <section class="sorae-create-section">
        <h3>Điều lệ và nội dung hiển thị</h3>
        {{#if this.keepLegacy}}<details><summary>Điều lệ cũ (giữ nguyên định dạng và ảnh nếu không sửa)</summary><RulesContent @blocks={{this.item.rules_blocks}} @plain={{this.item.rules}} /></details>{{/if}}
        {{#each this.editorKeys key="@identity" as |version|}}
          <NativeEditor @eventId={{this.item.id}} @title="Điều lệ / nội dung chương trình" @value={{this.markdown}} @onChange={{this.changeMarkdown}} @onBusy={{this.setRuleBusy}} @disabled={{@busy}} @maxLength={{10000}} />
          {{#if this.competition}}
            <NativeEditor @eventId={{this.item.id}} @title="Thông tin giải thưởng khác" @name="prizes" @value={{this.prizes}} @onChange={{this.changePrizes}} @onBusy={{this.setPrizesBusy}} @disabled={{@busy}} @maxLength={{5000}} />
            <input type="hidden" name="prizes_markdown" value={{this.prizesMarkdownFlag}} />
          {{else}}
            <input type="hidden" name="prizes" value={{this.prizes}} />
            <input type="hidden" name="prizes_markdown" value={{this.prizesMarkdownFlag}} />
          {{/if}}
        {{/each}}
        <input type="hidden" name="rules" value={{this.rulesValue}} />
        <input type="hidden" name="rules_markdown" value={{this.rulesMarkdownFlag}} />
      </section>
      {{#if this.showPrivacyNote}}<small class="sorae-note">Quyền riêng tư và thông tin công khai được chỉnh trong Điều hành chủ hồ sau khi lưu.</small>{{/if}}
      <div data-sorae-draft-slot></div>
      <div class="sorae-actions sorae-publish-actions">
        <button type="button" class="btn" {{on "click" @onCancel}} disabled={{this.savingDisabled}}>Quay lại</button>
        <button type="submit" class="btn btn-primary" disabled={{this.savingDisabled}}>{{this.submitTitle}}</button>
      </div>
    </form>
  </template>
}
