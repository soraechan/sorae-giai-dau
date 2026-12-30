import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";

const STATES = {
  draft: ["📝 Nháp", "Bổ sung hồ sơ và gửi quản trị viên duyệt."],
  pending: ["⏳ Chờ duyệt", "Giải chưa công khai và chưa được điều hành thi đấu."],
  changes: ["✎ Cần bổ sung", "Cập nhật hồ sơ và gửi duyệt lại."],
  rejected: ["✕ Từ chối", "Xem lý do và gửi lại sau khi điều chỉnh."],
  approved: ["✓ Đã duyệt đăng tải", "Chỉ xác nhận qua quy trình kiểm duyệt nội bộ."],
  suspended: ["⛔ Đình chỉ", "Liên hệ quản trị viên để xử lý."]
};
const label = state => STATES[state]?.[0] || "🛡 Chưa duyệt";
const formatMoney = value => Number(value || 0).toLocaleString("vi-VN") + " đ";
const sourceLabel = {owner:"Chủ hồ",sponsor:"Nhà tài trợ",mixed:"Chủ hồ và nhà tài trợ",none:"Không có thưởng"};
const rewardLabel = {cash:"Tiền",goods:"Hiện vật",mixed:"Tiền và hiện vật",none:"Không có thưởng"};
const actionLabel = {submit:"Gửi duyệt",review:"Kiểm duyệt",material_change:"Thay đổi nội dung",report:"Phản ánh",report_hold:"Giữ dữ liệu phản ánh",resolve_report:"Xử lý phản ánh",hold:"Giữ dữ liệu",release_hold:"Gỡ giữ dữ liệu",global_pause:"Tạm dừng toàn hệ thống",global_resume:"Mở lại hệ thống",revoke_organizer:"Khóa chủ giải",restore_organizer:"Mở khóa chủ giải"};

export default class SoraeSafe extends Component {
  @tracked busy = false;
  @tracked error = "";
  @tracked notice = "";
  @tracked queue = null;
  @tracked stateFilter = "pending";
  @tracked page = 1;
  @tracked auditPage = 1;
  @tracked opened = false;
  get item(){return this.args.item;}
  get safe(){return this.item?.safe;}
  get state(){return this.safe?.state || "draft";}
  get statusLabel(){return this.state==="approved" && !this.safe.allowed ? "⏸ Tạm dừng" : label(this.state);}
  get statusTone(){return this.state==="approved"&&!this.safe.allowed?"pending":this.state;}
  get description(){return this.state==="approved" && !this.safe.allowed ? "Tạm khóa điều hành và hiển thị công khai." : STATES[this.state]?.[1];}
  get declaration(){return this.safe?.declaration || {};}
  get canSubmit(){return this.item?.safe_can_submit && ["draft","changes","rejected"].includes(this.state);}
  get queueRows(){return (this.queue?.items||[]).map(t=>({...t,label:t.safe.state==="approved"&&!t.safe.allowed?"⏸ Tạm dừng":label(t.safe.state),tone:t.safe.state==="approved"&&!t.safe.allowed?"pending":t.safe.state,sourceLabel:sourceLabel[t.safe.declaration.source],rewardLabel:rewardLabel[t.safe.declaration.reward_type],feeLabel:formatMoney(t.snapshot.fee_vnd),surchargeLabel:formatMoney(t.snapshot.finance?.surcharge),budgetLabel:formatMoney(t.snapshot.finance?.budget),path:t.pond_id?"/quan-ly-ho-cau/giai-dau?pond_id="+t.pond_id+"&id="+t.id:"/giai-dau?id="+t.id,canApprove:t.safe.state==="pending",canSuspend:t.safe.state!=="suspended",canReinstate:t.safe.state==="suspended",canReturn:["pending","approved","suspended"].includes(t.safe.state)}));}
  get reports(){return (this.queue?.reports||[]).map(r=>({...r,date:new Date(r.created_at).toLocaleString("vi-VN",{timeZone:"Asia/Ho_Chi_Minh"})}));}
  get audit(){return (this.queue?.audit||[]).map(r=>({...r,label:actionLabel[r.operation]||r.operation,date:new Date(r.created_at).toLocaleString("vi-VN",{timeZone:"Asia/Ho_Chi_Minh"})}));}
  get hasPrevious(){return this.page>1;}
  get auditPrevious(){return this.auditPage>1;}
  @action async auditBy(delta){this.auditPage=Math.max(1,this.auditPage+delta);await this.loadQueue();}
  get counts(){return Object.entries(this.queue?.counts||{}).map(([state,count])=>({state,label:label(state),count}));}
  get pauseLabel(){return this.queue?.paused?"▶ Mở lại hệ thống":"⏸ Tạm dừng toàn hệ thống";}
  @action async toggleAdmin(){
    this.opened=!this.opened;
    if(this.opened)await this.loadQueue();
  }
  @action async loadQueue(){
    if(this.busy)return;
    this.busy=true;this.error="";
    try{this.queue=await ajax("/giai-dau/safe/admin.json",{data:{state:this.stateFilter,page:this.page,audit_page:this.auditPage}});}
    catch(e){this.error=this.errorText(e);}finally{this.busy=false;}
  }
  @action async chooseState(e){this.stateFilter=e.target.value;this.page=1;await this.loadQueue();}
  @action async pageBy(delta){this.page=Math.max(1,this.page+delta);await this.loadQueue();}
  errorText(e){return e?.jqXHR?.responseJSON?.errors?.join(" · ") || e?.responseJSON?.errors?.join(" · ") || "Không thực hiện được. Kiểm tra quyền và tải lại.";}
  async post(url,data,kind){
    if(this.busy)return false;
    this.busy=true;this.error="";this.notice="";
    try{await ajax(url,{type:"POST",data});this.notice="✓ Đã ghi nhận "+kind+".";return true;}
    catch(e){this.error=this.errorText(e);return false;}finally{this.busy=false;}
  }
  @action async submit(e){
    e.preventDefault();
    const data=Object.fromEntries(new FormData(e.currentTarget));
    if(!data.consent)return;
    data.terms_version=this.safe.version;data.consent="true";
    if(await this.post("/giai-dau/"+this.item.id+"/safe-submit.json",data,"hồ sơ kiểm duyệt"))window.location.reload();
  }
  @action async report(e){
    e.preventDefault();const form=e.currentTarget;
    const data=Object.fromEntries(new FormData(form));
    data.access=new URLSearchParams(window.location.search).get("access")||"";
    if(await this.post("/giai-dau/"+this.item.id+"/safe-report.json",data,"phản ánh"))form.reset();
  }
  @action async review(t,decision,e){
    const form=e.currentTarget.closest("form");
    if(!form.reportValidity())return;
    const data=Object.fromEntries(new FormData(form));
    if(decision==="approved"&&!data.verified){this.error="Cần xác nhận đã kiểm tra hồ sơ.";return;}
    if(!window.confirm("Xác nhận "+(decision==="reinstate"?"mở lại để duyệt lại":label(decision))+"?"))return;
    if(await this.post("/giai-dau/"+t.id+"/safe-review.json",{revision:t.safe.revision,reason:data.reason,verified:data.verified?"true":"false",decision},"quyết định"))await this.loadQueue();
  }
  @action async hold(t,e){
    const form=e.currentTarget.closest("form");if(!form.reportValidity())return;
    if(!window.confirm(t.safe.hold?"Gỡ giữ dữ liệu? Hồ đã lưu trữ có thể bị xóa theo lịch.":"Giữ dữ liệu giải và hồ liên quan?"))return;
    if(await this.post("/giai-dau/"+t.id+"/safe-hold.json",{revision:t.safe.revision,reason:form.elements.reason.value,hold:t.safe.hold?"false":"true"},"lưu giữ dữ liệu"))await this.loadQueue();
  }
  @action async restrict(t,e){
    const form=e.currentTarget.closest("form");if(!form.reportValidity())return;
    if(!window.confirm(t.revoked?"Mở lại quyền tổ chức?":"Khóa quyền tạo và điều hành giải của chủ hồ này?"))return;
    if(await this.post("/giai-dau/safe/restrict.json",{user_id:t.owner_id,reason:form.elements.reason.value,revoked:t.revoked?"false":"true"},"quyền tổ chức"))await this.loadQueue();
  }
  @action async pause(e){
    e.preventDefault();const reason=e.currentTarget.elements.reason.value;
    if(!window.confirm(this.pauseLabel+"?"))return;
    if(await this.post("/giai-dau/safe/global.json",{reason,paused:this.queue.paused?"false":"true"},"trạng thái hệ thống"))await this.loadQueue();
  }
  @action async resolveReport(r,e){
    e.preventDefault();const reason=e.currentTarget.elements.reason.value;
    if(await this.post("/giai-dau/safe/resolve-report.json",{report_id:r.id,reason},"xử lý phản ánh"))await this.loadQueue();
  }
  <template>
    <section class="sorae-safe" aria-label="SORAE SAFE">
      {{#if @admin}}
        <button type="button" class="ss-button ss-primary ss-admin-toggle" {{on "click" this.toggleAdmin}}>🛡 SORAE SAFE · Kiểm duyệt giải {{if this.opened "▴" "▾"}}</button>
        {{#if this.opened}}
          <div class="ss-card">
            <h2>🛡 Quản trị kiểm duyệt</h2>
            <p>Quản lý mọi giải và sự kiện, kể cả riêng tư. Không tự duyệt giải mình tổ chức hoặc đồng điều hành.</p>
            {{#if this.queue}}
              <div class="ss-stats">{{#each this.counts as |c|}}<div><span>{{c.label}}</span><strong>{{c.count}}</strong></div>{{/each}}</div>
              <form class="ss-form" {{on "submit" this.pause}}>
                <label>Lý do tạm dừng / mở lại<input name="reason" maxlength="1500" required placeholder="Ghi rõ lý do"/></label>
                <button type="submit" class="ss-button {{if this.queue.paused "ss-green" "ss-red"}}" disabled={{this.busy}}>{{this.pauseLabel}}</button>
              </form>
              <div class="ss-actions">
                <label>Trạng thái hồ sơ<select {{on "change" this.chooseState}} value={{this.stateFilter}}><option value="pending" selected>Chờ duyệt</option><option value="">Tất cả</option><option value="draft">Nháp</option><option value="changes">Cần bổ sung</option><option value="approved">Đã duyệt</option><option value="rejected">Từ chối</option><option value="suspended">Đình chỉ</option></select></label>
                <button type="button" class="ss-button" disabled={{this.busy}} {{on "click" this.loadQueue}}>↻ Làm mới</button>
              </div>
              {{#each this.queueRows key="id" as |t|}}
                <details class="ss-case">
                  <summary><span class="ss-badge" data-state={{t.tone}}>{{t.label}}</span><strong>#{{t.id}} · {{t.title}}</strong><span>{{t.pond_name}} · @{{t.owner}}</span></summary>
                  <div class="ss-case-body">
                    <div class="ss-grid">
                      <div><small>Chủ hồ</small><strong>@{{t.owner}} · ID {{t.owner_id}}</strong>{{#if t.revoked}}<span class="ss-badge" data-state="suspended">Đã khóa</span>{{/if}}</div>
                      <div><small>Nguồn thưởng</small><strong>{{t.sourceLabel}}</strong></div>
                      <div><small>Loại thưởng</small><strong>{{t.rewardLabel}}</strong></div>
                      <div><small>Phí giải / ca</small><strong>{{t.snapshot.fee_text}} {{t.feeLabel}}</strong></div>
                      <div><small>Phụ phí Manager</small><strong>{{t.surchargeLabel}}</strong></div>
                      <div><small>Ngân sách Manager</small><strong>{{t.budgetLabel}}</strong></div>
                    </div>
                    {{#if t.deleted}}<p>🗑 Giải trong thùng rác</p>{{/if}}
                    {{#if t.safe.hold}}<p class="ss-warning">🔒 Đang giữ dữ liệu</p>{{/if}}
                    {{#if t.safe.reason}}<p><strong>Lý do:</strong> {{t.safe.reason}}</p>{{/if}}
                    <p><strong>Nhà tài trợ:</strong> {{t.safe.declaration.sponsor}}</p>
                    <p><strong>Khai báo các khoản phí:</strong> {{t.safe.declaration.fees}}</p>
                    <p><strong>Giải thích:</strong> {{t.safe.declaration.explanation}}</p>
                    <p><strong>Rung/quà đột xuất:</strong> {{t.safe.declaration.spontaneous}}</p>
                    <p><strong>Điều lệ:</strong> {{t.snapshot.rules}}</p>
                    <p><strong>Giải thưởng:</strong> {{t.snapshot.prizes}}</p>
                    {{#each t.snapshot.award_categories as |a|}}<p>🏆 {{a.title}} · {{a.prize}} · {{a.criteria}}</p>{{/each}}
                    {{#each t.snapshot.gifts as |g|}}<p>🎁 {{g.title}} · {{g.reward}} · Số lượng {{g.stock}}</p>{{/each}}
                    <p><small>Cam kết {{t.safe.declaration.version}} · {{t.safe.declaration.consented_at}} · Bản hồ sơ {{t.safe.revision}}</small></p>
                    <a class="ss-button" href={{t.path}}>↗ Xem chương trình</a>
                    <form class="ss-form">
                      <label>Lý do / nội dung xử lý<textarea name="reason" required maxlength="1500" rows="2"></textarea></label>
                      {{#if t.canApprove}}<label class="ss-check"><input type="checkbox" name="verified" value="true"/> Tôi đã kiểm tra chủ hồ, nguồn thưởng, phí, tài trợ và điều lệ.</label>{{/if}}
                      <div class="ss-actions">
                        {{#if t.canApprove}}<button type="button" class="ss-button ss-green" disabled={{this.busy}} {{on "click" (fn this.review t "approved")}}>✓ Duyệt đăng tải</button>{{/if}}
                        {{#if t.canReturn}}<button type="button" class="ss-button ss-amber" disabled={{this.busy}} {{on "click" (fn this.review t "changes")}}>✎ Yêu cầu bổ sung</button><button type="button" class="ss-button ss-red" disabled={{this.busy}} {{on "click" (fn this.review t "rejected")}}>✕ Từ chối</button>{{/if}}
                        {{#if t.canSuspend}}<button type="button" class="ss-button ss-red" disabled={{this.busy}} {{on "click" (fn this.review t "suspended")}}>⛔ Đình chỉ</button>{{/if}}
                        {{#if t.canReinstate}}<button type="button" class="ss-button ss-amber" disabled={{this.busy}} {{on "click" (fn this.review t "reinstate")}}>↻ Mở lại để duyệt</button>{{/if}}
                        <button type="button" class="ss-button" disabled={{this.busy}} {{on "click" (fn this.hold t)}}>{{if t.safe.hold "🔓 Gỡ giữ dữ liệu" "🔒 Giữ dữ liệu"}}</button>
                        <button type="button" class="ss-button ss-amber" disabled={{this.busy}} {{on "click" (fn this.restrict t)}}>{{if t.revoked "🔓 Mở khóa chủ giải" "🔒 Khóa chủ giải"}}</button>
                      </div>
                    </form>
                  </div>
                </details>
              {{else}}<p>Không có hồ sơ trong trạng thái này.</p>{{/each}}
              <div class="ss-actions"><button type="button" class="ss-button" disabled={{if this.hasPrevious this.busy true}} {{on "click" (fn this.pageBy -1)}}>← Trước</button><span>Trang {{this.page}}</span><button type="button" class="ss-button" disabled={{if this.queue.has_more this.busy true}} {{on "click" (fn this.pageBy 1)}}>Sau →</button></div>
              <details class="ss-case"><summary>🚩 Phản ánh gần nhất</summary><div class="ss-case-body">
                {{#each this.reports as |r|}}<div class="ss-log"><strong>#{{r.id}} · Giải #{{r.tournament_id}} · {{if r.resolved "✓ Đã xử lý" "⏳ Chờ xử lý"}}</strong><small>{{r.date}} · Người gửi ID {{r.actor_id}}</small><p>{{r.reason}}</p>{{#unless r.resolved}}<form class="ss-form" {{on "submit" (fn this.resolveReport r)}}><label>Kết quả xử lý<textarea name="reason" required maxlength="1500" rows="2"></textarea></label><button class="ss-button ss-green" type="submit" disabled={{this.busy}}>✓ Đánh dấu đã xử lý</button></form>{{/unless}}</div>{{else}}<p>Chưa có phản ánh.</p>{{/each}}
              </div></details>
              <details class="ss-case"><summary>📋 Nhật ký kiểm duyệt gần nhất</summary><div class="ss-case-body">
                {{#each this.audit as |r|}}<div class="ss-log"><strong>{{r.label}} {{#if r.tournament_id}}· Giải #{{r.tournament_id}}{{/if}}</strong><small>{{r.date}} · Tài khoản ID {{r.actor_id}}</small>{{#if r.reason}}<p>{{r.reason}}</p>{{/if}}</div>{{else}}<p>Chưa có thao tác.</p>{{/each}}
                <div class="ss-actions"><button type="button" class="ss-button" disabled={{if this.auditPrevious this.busy true}} {{on "click" (fn this.auditBy -1)}}>← Trước</button><span>Trang {{this.auditPage}}</span><button type="button" class="ss-button" disabled={{if this.queue.audit_more this.busy true}} {{on "click" (fn this.auditBy 1)}}>Sau →</button></div>
              </div></details>
            {{else}}<p>Đang tải hồ sơ…</p>{{/if}}
          </div>
        {{/if}}
      {{else if @item}}
        {{#if @item.can_manage}}
          <div class="ss-card">
            <div class="ss-heading"><h2>🛡 SORAE SAFE</h2><span class="ss-badge" data-state={{this.statusTone}}>{{this.statusLabel}}</span></div>
            <p>{{this.description}}</p>{{#if this.safe.reason}}<p class="ss-warning">📌 {{this.safe.reason}}</p>{{/if}}
            {{#if this.safe.hold}}<p class="ss-warning">🔒 Dữ liệu đang được lưu giữ.</p>{{/if}}
            {{#if this.canSubmit}}
              <details class="ss-case"><summary>📝 Khai báo &amp; gửi duyệt</summary><div class="ss-case-body">
                <form class="ss-form" {{on "submit" this.submit}}>
                  <div class="ss-grid">
                    <label>Nguồn phần thưởng<select name="source" required><option value="">Chọn nguồn</option><option value="owner">Chủ hồ chi trả</option><option value="sponsor">Nhà tài trợ</option><option value="mixed">Chủ hồ và nhà tài trợ</option><option value="none">Không có thưởng</option></select></label>
                    <label>Loại phần thưởng<select name="reward_type" required><option value="">Chọn loại</option><option value="cash">Tiền</option><option value="goods">Hiện vật</option><option value="mixed">Tiền và hiện vật</option><option value="none">Không có thưởng</option></select></label>
                  </div>
                  <label>Nhà tài trợ (nếu có)<input name="sponsor" value={{this.declaration.sponsor}} maxlength="500"/></label>
                  <label>Các khoản thu và giá ca<textarea name="fees" required maxlength="1000" rows="2" placeholder="Ghi rõ giá ca, phí tham gia, phụ phí; ghi Không nếu miễn phí">{{this.declaration.fees}}</textarea></label>
                  <label>Nguồn tiền, thể lệ và cơ cấu giải<textarea name="explanation" required maxlength="2000" rows="3" placeholder="Giải thích nguồn thưởng và cách xác định giải">{{this.declaration.explanation}}</textarea></label>
                  <label>Rung/quà đột xuất (nếu có)<textarea name="spontaneous" maxlength="1000" rows="2" placeholder="Nguồn, loại, giá trị tối đa và cách trao">{{this.declaration.spontaneous}}</textarea></label>
                  <div class="ss-terms"><strong>Cam kết tổ chức · {{this.safe.version}}</strong><ul><li>Không tổ chức cá độ, đánh bạc, góp tiền tạo cược hoặc thanh toán thắng thua.</li><li>Không dùng Sorae để nhận cược, thu hộ tiền cược hoặc quảng bá cá độ.</li><li>Khai báo trung thực nguồn thưởng, phí, tài trợ; không thay đổi nội dung đã duyệt trái với hồ sơ.</li><li>Chủ hồ chịu trách nhiệm về chương trình thực tế, chấp hành quy định và hợp tác khi có yêu cầu kiểm tra.</li></ul><p>Việc duyệt đăng tải nội bộ không phải giấy phép hay xác nhận tính hợp pháp.</p></div>
                  <label class="ss-check"><input type="checkbox" name="consent" required value="true"/> Tôi đã đọc, hiểu và cam kết thực hiện.</label>
                  <button type="submit" class="ss-button ss-primary" disabled={{this.busy}}>📨 Gửi quản trị viên duyệt</button>
                </form>
              </div></details>
            {{/if}}
          </div>
        {{else if @item.logged_in}}
          <details class="ss-case"><summary>🚩 Phản ánh chương trình</summary><div class="ss-case-body"><form class="ss-form" {{on "submit" this.report}}><label>Nội dung phản ánh<textarea name="reason" required maxlength="1500" rows="3" placeholder="Mô tả sự việc cần quản trị viên kiểm tra"></textarea></label><button type="submit" class="ss-button ss-red" disabled={{this.busy}}>Gửi phản ánh riêng cho quản trị viên</button></form></div></details>
        {{/if}}
      {{/if}}
      {{#if this.error}}<p class="ss-error" role="alert">{{this.error}}</p>{{/if}}
      {{#if this.notice}}<p class="ss-notice" role="status">{{this.notice}}</p>{{/if}}
    </section>
  </template>
}
