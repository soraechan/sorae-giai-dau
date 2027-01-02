import DateTime from "./sorae-datetime";
import { draftForm, scopeFor, clearDraft, visibleEditor } from "../lib/sorae-drafts";
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";
import TournamentForm from "./sorae-giai-dau-form";
import LiveBoard from "./sorae-live-board";
import TournamentMedia from "./sorae-tournament-media";
import ShareTournament from "./sorae-share-tournament";
import RulesContent from "./sorae-rules-content";
import TournamentQR from "./sorae-tournament-qr";
import Privacy from "./sorae-privacy";
import ChangeLog from "./sorae-change-log";
import Operators from "./sorae-operators";

const VND = new Intl.NumberFormat("vi-VN", { style: "currency", currency: "VND" });

export default class TournamentBoard extends Component {
  @tracked preview = false;
  @tracked publicItem = null;
  @tracked previewError = "";
  @tracked directorySnapshot = null;
  directoryPending = false;
  previewSequence = 0;
  get managerContext(){return Boolean(this.args.model.manager_context);}
  get managerPondId(){return this.args.model.manager_pond?.id;}
  get managerFinance(){return "/quan-ly-ho-cau?pond_id="+encodeURIComponent(this.managerPondId||"")+"&tab=finance"+(this.item?.id?"&program_id="+encodeURIComponent(this.item.id):"");}
  get managerHome(){return "/quan-ly-ho-cau?pond_id="+encodeURIComponent(this.managerPondId||"");}
  get managerList(){return this.managerHome+"&tab=live";}
  managerDetail(id){return "/quan-ly-ho-cau/giai-dau?pond_id="+encodeURIComponent(this.managerPondId)+"&id="+encodeURIComponent(id);}
  get managerQuery(){return this.managerContext?{manager_pond_id:this.managerPondId}:{};}
  get trashLink(){return this.listURL({trash:true,page:null});}
  get untrashLink(){return this.listURL({trash:null,page:null});}
  get canOwnerMenu(){return Boolean(this.item?.can_edit||this.item?.can_delete||this.item?.can_manage_operators||this.item?.can_manage);}
  get canSwitch(){return this.item?.is_live && this.item?.can_manage && !this.args.model.tv;}
  get directoryModel(){return this.directorySnapshot || this.args.model;}
  constructor(...args){
    super(...args);
    this.creating=Boolean(this.args.model.manager_context && this.args.model.can_create && this.args.model.open_create);
    if(this.canSwitch && new URLSearchParams(window.location.search).get("sorae_preview")==="1") this.viewPublic();
    this.directoryPoll=setInterval(()=>this.refreshDirectory(),60000);
    this.directoryPoll.unref?.();
  }
  willDestroy(){super.willDestroy();clearInterval(this.directoryPoll);this.previewSequence++;}
  setPreviewURL(on){const url=new URL(window.location.href);if(on)url.searchParams.set("sorae_preview","1");else url.searchParams.delete("sorae_preview");window.history.replaceState(window.history.state,"",url);}
  @action viewManage(){if(!this.args.inline)this.setPreviewURL(false);this.previewSequence++;this.preview=false;this.previewError="";requestAnimationFrame(()=>window.scrollTo(0,this.manageScroll||0));}
  @action async viewPublic(){
    if(!this.canSwitch)return;
    if(!this.args.inline)this.setPreviewURL(true);
    if(!this.preview)this.manageScroll=window.scrollY;this.preview=true;this.publicItem=null;this.previewError="";
    const seq=++this.previewSequence;
    try{
      const item=await ajax(`/giai-dau/${this.item.id}.json`,{data:{...this.managerQuery,view:"public",access:new URLSearchParams(window.location.search).get("access")}});
      if(seq===this.previewSequence&&!this.isDestroying){this.publicItem=item;window.scrollTo(0,0);}
    }catch{if(seq===this.previewSequence)this.previewError="Không tải được chế độ xem. Vui lòng thử lại.";}
  }
  directoryEditorOpen(root){
    const f=root?.querySelector(".sorae-directory-filter");
    return Boolean(!root||root.querySelector(".sorae-directory-menu[open]")||f?.contains(document.activeElement)||f?.elements.q?.value!==(this.args.model.q||"")||f?.elements.day?.value!==(this.args.model.day||""));
  }
  async refreshDirectory(){
    if(this.args.model.item||this.creating||this.copying||this.busy||this.directoryPending||document.hidden)return;
    const root=document.querySelector(".sorae-giai-dau");
    if(this.directoryEditorOpen(root))return;
    this.directoryPending=true;
    try{
      const query=new URL(this.listURL({page:this.directoryModel.page}),window.location.origin).searchParams;
      const result=await ajax("/giai-dau/list.json",{data:{...Object.fromEntries(query),...this.managerQuery}});
      if(!this.isDestroying&&!this.args.model.item&&!this.creating&&!this.copying&&!this.busy&&!this.directoryEditorOpen(root)) this.directorySnapshot=result;
    }catch{/* keep existing directory on network error */}
    finally{this.directoryPending=false;}
  }
  get draftScope(){return scopeFor(this,this.item?.id);}
  @tracked creating = false;
  @tracked editing = false;
  @tracked busy = false;
  @tracked error = "";
  @tracked editSnapshot = null;
  @tracked copying = false;
  @tracked copySource = null;
  get copyItem(){return this.copySource || this.item;}
  get copyScope(){return scopeFor(this,this.copyItem?.id);}

  get item() {
    const original = this.args.model.item;
    const t = original && this.editSnapshot?.id === original.id ? this.editSnapshot : original;
    if (!t) {
      return null;
    }
    const own = t.own_registration;
    return {
      ...t,
      fee_label: t.display?.location === false ? "" : t.fee_text || (t.fee_vnd ? VND.format(t.fee_vnd) : "Miễn phí"),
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
        can_manual_cancel: t.status === "open" && ["pending","approved"].includes(r.status),
        can_score: ["running","finished"].includes(t.status) && r.status === "approved",
        needs_reason: t.status === "finished" || r.weight_grams != null,
        has_final_score: t.status === "finished" && r.status === "approved",
      })),
    };
  }

  remaining(t){if(!t.display?.schedule || t.status!=="running")return "";const now=Date.parse(this.directoryModel.server_now)||Date.now();if(Date.parse(t.starts_at_iso)>now)return "";const minutes=Math.max(0,Math.ceil((Date.parse(t.ends_at_iso)-now)/60000));return Number.isFinite(minutes)&&minutes>0?`Còn ${Math.floor(minutes/60)}h ${minutes%60}p`:"";}
  cardInitials(t) {
    const name = (t.pond_name || t.title || "").trim().replace(/^hồ\s+câu\s*/iu, "");
    return name.split(/\s+/).filter(Boolean).slice(0, 2).map(word => Array.from(word)[0]).join("").toLocaleUpperCase("vi-VN") || "🎣";
  }
  cardTime(t, includeRemaining=true) {
    if (!t.display?.schedule) return "";
    const remaining = this.remaining(t);
    if (includeRemaining && remaining) return remaining;
    // Dates are already formatted in Vietnam time by the existing API.
    const start = t.starts_label || "";
    const end = t.ends_label || "";
    if (!start || !end || start === end) return start || end;
    const [startDay, startHour] = start.split(" · ");
    const [endDay, endHour] = end.split(" · ");
    if (startDay === endDay && startHour && endHour) return start + " – " + endHour;
    return start + " – " + end;
  }
  get items() {
    return (this.directoryModel.items || []).map((t) => ({
      ...t,
      link: this.managerContext?this.managerDetail(t.id):(t.public_path || `/giai-dau?id=${t.id}`),
      fee_label: t.display?.location === false ? "" : t.fee_text || (t.fee_vnd ? VND.format(t.fee_vnd) : "Miễn phí"),
      remainingLabel:this.remaining(t),
      logo: t.pond_logo?.url || t.event_logo?.url,
      initials: this.cardInitials(t),
      compactTime: this.cardTime(t),
      occupancyProgress:Math.max(0,Math.min(Number(t.capacity)||1,Number(t.approved_count)||0)),
      scheduleTime:this.cardTime(t,false),
      isLiveCard:t.mode==="live",
      manageLink: this.managerContext?this.managerDetail(t.id):(t.public_path || `/giai-dau?id=${t.id}`)+((t.public_path || "").includes("?") || !t.public_path?"&":"?")+"manage=true",
      hasActions: Boolean(t.share_path || t.can_delete || t.can_manage),
      statusBucket: t.list_bucket || (t.status === "settling" ? "settling" : t.status === "running" ? "running" : t.status === "finished" ? "finished" : t.status === "cancelled" ? "cancelled" : "upcoming"),
      kindLabel: ({tournament:"Giải đấu",event:"Sự kiện Rung / quà",daily:"Hoạt động hồ câu"})[t.program_kind] || "Giải đấu",
      privateLabel: t.visibility_mode === "private" ? "Riêng tư" : t.visibility_mode === "link" ? "Chỉ qua liên kết" : "",
      hasWeighCount: Number.isFinite(t.weigh_count),
      isRunning: t.status === "running",
      isWaiting: t.status === "settling" || (t.status === "running" && t.display?.schedule && Date.parse(t.ends_at_iso) <= Date.now()),
      isFinished: t.status === "finished",
      previewAwards: (t.preview_awards || []).map(a => ({...a, value: a.kind === "most" ? `${a.fish_count} con` : `${(a.weight_grams/1000).toLocaleString("vi-VN",{maximumFractionDigits:3})} kg`})),
    }));
  }
  get sections(){
    const groups = [{key:"running",label:"Đang diễn ra"},{key:"settling",label:"Chờ tổng kết"},{key:"upcoming",label:"Sắp diễn ra / nhận đặt ô"},{key:"finished",label:"Kết quả gần đây"},{key:"cancelled",label:"Đã hủy"}];
    const items = this.items;
    return groups.map(g=>({...g,items:items.filter(t=>g.key===(t.list_bucket || (t.isWaiting?"settling":t.isRunning?"running":t.isFinished?"finished":t.status==="cancelled"?"cancelled":"upcoming")))})).filter(g=>g.items.length);
  }
  get directoryItems(){ return this.sections.flatMap(group => group.items.map(item => ({...item, statusBucket:group.key}))); }
  get totals(){
    const t=this.directoryModel.totals||{};
    return [{key:"",label:"Tất cả",count:Object.values(t).reduce((a,b)=>a+b,0)}, {key:"running",label:"Đang diễn ra",count:t.running||0},{key:"settling",label:"Chờ tổng kết",count:t.settling||0},{key:"upcoming",label:"Sắp diễn ra",count:t.upcoming||0},{key:"finished",label:"Đã kết thúc",count:t.finished||0},{key:"cancelled",label:"Đã hủy",count:t.cancelled||0}].map(x=>({...x,link:this.listURL({status:x.key,page:null}),active:(this.directoryModel.status||"")===x.key}));
  }
  get kinds(){return [{key:"",label:"Tất cả"},{key:"tournament",label:"Giải đấu"},{key:"event",label:"Rung & quà"},{key:"daily",label:"Hoạt động hồ câu"}].map(x=>({...x,link:this.listURL({kind:x.key,page:null}),active:(this.directoryModel.kind||"")===x.key}));}
  listURL(patch={}){
    const m=this.directoryModel;
    const data={pond:m.pond,kind:m.kind,day:m.day,owner:m.owner,q:m.q,status:m.status,mine:m.mine?"true":null,trash:m.trash?"true":null,...patch};
    const params=new URLSearchParams();
    for(const [key,value] of Object.entries(data))if(value)params.set(key,value);
    if(this.managerContext){params.set("pond_id",this.managerPondId);return "/quan-ly-ho-cau/giai-dau?"+params.toString();}
    return "/giai-dau"+(params.toString()?"?"+params.toString():"");
  }
  get mineLink(){return this.managerContext?this.listURL({mine:true,page:null}):"/giai-dau?mine=true";}
  get allLink(){return this.managerContext?"/quan-ly-ho-cau/giai-dau?pond_id="+encodeURIComponent(this.managerPondId):"/giai-dau";}
  get pondLink() { return this.listURL({day:null}); }
  get todayLink() {
    const parts = Object.fromEntries(new Intl.DateTimeFormat("en-GB",{timeZone:"Asia/Ho_Chi_Minh",year:"numeric",month:"2-digit",day:"2-digit"}).formatToParts(new Date()).map(p => [p.type,p.value]));
    return this.listURL({day:`${parts.year}-${parts.month}-${parts.day}`,page:null});
  }
  get previousPage() {return this.directoryModel.page>1?this.listURL({page:this.directoryModel.page-1}):null;}
  get nextPage() {return this.directoryModel.has_more?this.listURL({page:this.directoryModel.page+1}):null;}
  @action filterList(event){
    event.preventDefault();
    const data=Object.fromEntries(new FormData(event.currentTarget));
    window.location.assign(this.listURL({q:data.q?.trim(),day:data.day,page:null}));
  }

  @action closeDirectoryMenu(event){
    if(event.target.closest("button"))event.currentTarget.closest("details")?.removeAttribute("open");
  }
  @action async shareCard(path,title){
    const url=new URL(path,window.location.origin).href;
    try { if(navigator.share){await navigator.share({title,url});return;} } catch(e){if(e.name==="AbortError")return;}
    try { await navigator.clipboard.writeText(url);window.alert("Đã sao chép liên kết."); } catch {window.prompt("Sao chép liên kết:",url);}
  }
  @action toggleCopy() { this.copying = !this.copying; if(!this.copying)this.copySource=null; this.error = ""; }
  @action openCopyFromList(item){if(this.busy || !item?.can_delete)return;this.copySource=item;this.copying=true;this.error="";requestAnimationFrame(()=>document.querySelector("#sorae-copy-form")?.scrollIntoView({block:"center",behavior:"smooth"}));}
  @action copyTournament(event) {
    event.preventDefault();
    const form=event.currentTarget;
    const data = Object.fromEntries(new FormData(form));
    if (!window.confirm("Công bố giải mới từ mẫu giải này? Không sao chép người tham gia, ô hay kết quả.")) { return; }
    this.execute(`/giai-dau/${this.copyItem.id}/copy.json`, data, "POST", (result) => {clearDraft(form);if(this.args.inline)this.args.onCreated?.(result.id);else window.location.assign(this.managerContext?this.managerDetail(result.id):result.public_path);});
  }

  @action openCreate() {
    this.copying=false;this.copySource=null;
    this.creating = true;
    this.error = "";
  }

  @action async reloadMedia() { if(!this.item?.id)return; const access=new URLSearchParams(window.location.search).get("access"); const data=await ajax(`/giai-dau/${this.item.id}.json`,{data:{...this.managerQuery,...(access?{access}:{})}});if(this.args.inline||!visibleEditor(document.querySelector(".sorae-giai-dau"),true))this.editSnapshot=data; }
  @action openEdit() {
    if (this.busy || !this.item?.id) { return; }
    // The LIVE child polls independently. Always fetch the current status and
    // allowed edits before opening the parent form, even after a just-started LIVE.
    const id = this.item.id;
    return this.execute(`/giai-dau/${id}.json`, this.managerQuery, "GET", (data) => {
      if (!data.can_edit) {
        this.error = "Bạn không còn quyền chỉnh sửa giải này.";
        return;
      }
      this.editSnapshot = data;
      this.editing = true;
    });
  }

  @action deleteTournament(id, title) {
    if (this.busy || !window.confirm(`Xóa giải “${title}” khỏi Sorae.vn? Giải và kết quả sẽ không còn hiển thị công khai. Bạn hoặc quản trị viên có thể khôi phục từ thùng rác.`)) { return; }
    return this.execute(`/giai-dau/${id}.json`, { confirm: "true" }, "DELETE", () => {
      if (this.item) {
        if(this.args.inline)this.args.onClose?.();else window.location.assign(this.managerContext?this.managerList:this.allLink);
      } else {
        window.location.reload();
      }
    });
  }

  @action restoreTournament(id, title) {
    if (this.busy || !window.confirm(`Khôi phục giải “${title}” và hiển thị lại công khai?`)) { return; }
    return this.execute(`/giai-dau/${id}/restore.json`, {}, "POST", () => window.location.reload());
  }

  @action cancelForm() {
    if(this.creating&&this.managerContext){if(this.args.inline)this.args.onClose?.();else window.location.assign(this.managerList);return;}
    this.creating = false;
    this.editing = false;
    this.error = "";
  }

  async execute(url, data, method = "POST", onSuccess = () => this.reloadMedia()) {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.error = "";
    try {
      const access = new URLSearchParams(window.location.search).get("access");
      const response = await ajax(url, { type: method, data: {...data, ...this.managerQuery, ...(access ? {access} : {})} });
      await onSuccess(response);
    } catch (error) {
      const details = error?.jqXHR?.responseJSON || error?.responseJSON;
      this.error = details?.errors?.join(". ") || "Không thực hiện được thao tác. Vui lòng thử lại hoặc kiểm tra quyền quản lý.";
    } finally {
      this.busy = false;
    }
  }

  @action save(event, edited) {
    event.preventDefault();
    const form=event.currentTarget;
    const tournament = Object.fromEntries(new FormData(form));
    if(edited){
      for(const field of ["rules","prizes"]){
        if(edited[field==="rules"?"omitRules":"omitPrizes"]){delete tournament[field];delete tournament[field+"_markdown"];}
        else {tournament[field]=edited[field];tournament[field+"_markdown"]=edited[field+"_markdown"];}
      }
    }
    let awardChange={};
    if(this.editing && !this.item.can_edit_full && tournament.award_categories_json){
      const comparable=rows=>rows.map(row=>[row.key,row.kind,row.title,row.criteria||"",row.species||"",row.target_grams??null,row.min_weight_grams??null,row.priority??null,row.tie_break||"earliest",row.kind==="most"?(row.species_scope||"common"):null,row.decision_mode||null]);
      if(JSON.stringify(comparable(JSON.parse(tournament.award_categories_json)))!==JSON.stringify(comparable(this.item.award_categories||[]))){
        if(!window.confirm("Thay đổi hạng mục trong giải đang diễn ra có thể đổi kết quả tạm thời. Đồng ý tiếp tục?"))return;
        const reason=window.prompt("Lý do chỉnh sửa hạng mục (tối thiểu 3 ký tự):");
        if(!reason || reason.trim().length<3)return;
        awardChange={award_change_confirm:"true",award_change_reason:reason.trim()};
      }
    }
    if (tournament.mode === "live" || (this.editing && this.item.mode === "live" && this.item.can_edit_scoring)) {
      if (form.elements.namedItem("one_award_per_seat")) tournament.one_award_per_seat = tournament.one_award_per_seat || "false";
      if (form.elements.namedItem("photo_required")) tournament.photo_required = tournament.photo_required || "false";
    }
    if (this.editing) {
      const suffix = this.item.can_edit_full ? "" : "/info";
      this.execute(`/giai-dau/${this.item.id}${suffix}.json`, { tournament, ...awardChange }, "PUT", async()=>{clearDraft(form);try{await this.reloadMedia();}finally{this.editing=false;}});
    } else {
      this.execute("/giai-dau/create.json", { tournament }, "POST", (data) => {
        clearDraft(form); if(this.args.inline){this.args.onCreated?.(data.id);}else window.location.assign(this.managerContext?this.managerDetail(data.id):(data.public_path || `/giai-dau?id=${data.id}`));
      });
    }
  }

  @action addRegistration(event) {
    event.preventDefault();
    const form=event.currentTarget, data=Object.fromEntries(new FormData(form));
    this.execute(`/giai-dau/${this.item.id}/manual-registration.json`, data,"POST",async()=>{form.reset();await this.reloadMedia();});
  }
  @action cancelRegistration(id) {
    if(window.confirm("Hủy đăng ký cần thủ?"))this.execute(`/giai-dau/${this.item.id}/registrations/${id}/manual-withdraw.json`, {});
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
      finished: "Công bố bảng xếp hạng? Có thể đính chính sau khi kết thúc.",
      reopened: "Mở lại giải đã kết thúc và chuyển về trạng thái đang thi đấu?",
      cancelled: "Hủy giải đấu? Thao tác này không thể hoàn tác.",
    };
    if (window.confirm(messages[target])) {
      const reason = target === "reopened" ? window.prompt("Lý do mở lại giải (3–200 ký tự):") : null;
      if (target === "reopened" && (reason === null || reason.trim().length < 3)) { return; }
      this.execute(`/giai-dau/${this.item.id}/transition.json`, { target, reason });
    }
  }

  @action draw() {
    if (window.confirm("Bốc thăm ngẫu nhiên số ghế từ 1 đến số lượng cần thủ được duyệt? Chỉ thực hiện một lần.")) {
      this.execute(`/giai-dau/${this.item.id}/draw.json`, {});
    }
  }

  @action score(registrationId, event) {
    event.preventDefault();
    const form=event.currentTarget;
    const data=Object.fromEntries(new FormData(form));
    this.execute(`/giai-dau/${this.item.id}/registrations/${registrationId}/result.json`, data,"POST",async()=>{clearDraft(form);await this.reloadMedia();});
  }

  <template>
    <section class="sorae-giai-dau" data-preview={{this.preview}} data-inline={{@inline}}>
      {{#unless @inline}}<div class="sorae-top sorae-top-0133">
        {{#if this.managerContext}}<a href={{this.managerList}} class="sorae-kicker">← SORAE Manager</a>{{#unless this.item}}{{#unless this.creating}}<a href={{this.managerHome}}>Điều hành hồ</a>{{/unless}}{{/unless}}{{else}}<a href="/giai-dau" class="sorae-kicker">Sorae Trực Tiếp</a>{{#if @model.manager_entry}}<a class="btn" href="/quan-ly-ho-cau">Quản lý hồ câu</a>{{/if}}{{/if}}
        <div class="sorae-actions">
          {{#unless this.item}}
            {{#unless this.creating}}
              {{#if @model.can_manage_trash}}
                {{#if @model.trash}}<a class="btn" href={{this.untrashLink}}>Danh sách giải</a>{{else}}<a class="btn" href={{this.trashLink}}>Thùng rác</a>{{/if}}
              {{/if}}
              {{#if @model.can_create}}
                <button type="button" class="btn btn-primary" {{on "click" this.openCreate}}>+ Tạo chương trình</button>
              {{/if}}
            {{/unless}}
          {{/unless}}
        </div>
      </div>

      {{/unless}}
      {{#if @inline}}<div class="sl054-toolbar"><button type="button" class="btn" {{on "click" @onClose}}>← Danh sách giải</button>{{#if this.canSwitch}}<div class="sl052-view-switch">{{#if this.preview}}<button type="button" class="btn" {{on "click" this.viewManage}}>← Về điều hành</button>{{else}}<button type="button" class="btn" {{on "click" this.viewPublic}}>👁 Xem như cần thủ</button>{{/if}}</div>{{/if}}{{#unless this.preview}}{{#unless this.editing}}{{#if this.canOwnerMenu}}<details class="sl054-inline-settings"><summary>⚙ Thiết lập</summary><div class="sl054-settings-body">{{#if this.item.can_edit}}<button class="btn btn-primary" type="button" disabled={{this.busy}} {{on "click" this.openEdit}}>✎ Thông tin &amp; thiết lập giải</button>{{/if}}{{#if this.item.can_manage_operators}}<Operators @item={{this.item}} />{{/if}}{{#if this.item.can_manage_privacy}}<Privacy @item={{this.item}} @onRefresh={{this.reloadMedia}} />{{/if}}{{#if this.item.can_delete}}<button type="button" class="btn" disabled={{this.busy}} {{on "click" this.toggleCopy}}>▣ Sao chép giải đấu</button><button type="button" class="btn btn-danger" disabled={{this.busy}} {{on "click" (fn this.deleteTournament this.item.id this.item.title)}}>🗑 Chuyển vào thùng rác</button>{{/if}}</div></details>{{/if}}{{/unless}}{{/unless}}</div>{{/if}}
      {{#if this.canSwitch}}
        {{#unless @inline}}<div class="sl052-view-switch">{{#if this.preview}}<button type="button" class="btn" {{on "click" this.viewManage}}>← Về điều hành</button>{{else}}<button type="button" class="btn" {{on "click" this.viewPublic}}>👁 Xem như cần thủ</button>{{/if}}</div>{{/unless}}
        {{#if this.preview}}
          {{#if this.publicItem}}
            {{#if (if this.publicItem.share_path false true)}}<p class="sorae-note">Chương trình riêng tư: khách không thể truy cập. Đây là bản xem trước nội dung đã lọc.</p>{{/if}}
            <LiveBoard @item={{this.publicItem}} @managerPondId={{this.managerPondId}} @preview={{true}} />
          {{else if this.previewError}}<p class="sorae-error">{{this.previewError}}</p><button type="button" class="btn" {{on "click" this.viewPublic}}>Thử lại</button>
          {{else}}<p role="status">Đang tải chế độ xem…</p>{{/if}}
        {{/if}}
      {{/if}}
      <div class="sorae-mode-panel" hidden={{this.preview}}>
      {{#unless @inline}}{{#unless @model.tv}}{{#unless this.editing}}{{#if this.canOwnerMenu}}
        <details class="sorae-owner-menu sorae-owner-menu-0133"><summary>⚙ Quản lý giải đấu <span>Thiết lập &amp; thao tác</span></summary>
          <div class="sorae-owner-menu-actions">
            {{#if this.item.can_edit}}<button class="btn btn-primary" type="button" disabled={{this.busy}} {{on "click" this.openEdit}}>✎ Thông tin &amp; thiết lập giải</button>{{/if}}
            {{#if this.managerContext}}{{#unless @inline}}<a class="btn" href={{this.managerList}}>🏆 Giải đấu của hồ</a>{{/unless}}{{else}}{{#if this.item.manager_path}}<a class="btn" href={{this.item.manager_path}}>▦ Điều hành trong Manager</a>{{/if}}{{/if}}
            {{#if this.item.can_delete}}<button type="button" class="btn" disabled={{this.busy}} {{on "click" this.toggleCopy}}>▣ Sao chép giải đấu</button><button type="button" class="btn btn-danger" disabled={{this.busy}} {{on "click" (fn this.deleteTournament this.item.id this.item.title)}}>🗑 Chuyển vào thùng rác</button>{{/if}}
          </div>
          {{#if this.item.can_manage_operators}}<Operators @item={{this.item}} />{{/if}}{{#if this.item.manager_managed}}{{#if this.item.can_manage_privacy}}<Privacy @item={{this.item}} @onRefresh={{this.reloadMedia}} />{{/if}}{{/if}}
        </details>
      {{/if}}{{/unless}}{{/unless}}{{/unless}}
      {{#if this.error}}
        <div class="sorae-error" role="alert">{{this.error}}</div>
      {{/if}}

      {{#unless this.item.is_live}}{{#if this.item.can_manage_privacy}}{{#unless @model.tv}}{{#unless this.editing}}<Privacy @item={{this.item}} @onRefresh={{this.reloadMedia}} />{{/unless}}{{/unless}}{{/if}}{{/unless}}
      {{#if this.copying}}
        <form id="sorae-copy-form" class="sorae-form" {{draftForm this.copyScope "copy" true}} {{on "submit" this.copyTournament}}>
          <h2>Sao chép giải đấu</h2>
          <p>Giữ điều lệ, logo, ảnh phần thưởng và thể thức. Giải mới không có đăng ký, ô nhận, cân cá hay ảnh trao giải.</p>
          <label>Tên giải mới<input name="title" required maxlength="140" value={{this.copyItem.title}} /></label>
          <div class="sorae-form-grid">
            <label>Bắt đầu (giờ Việt Nam)<DateTime @name="starts_at" @required={{true}} /></label>
            <label>Kết thúc (giờ Việt Nam)<DateTime @name="ends_at" @required={{true}} /></label>
          </div>
          <div class="sorae-actions"><button class="btn btn-primary" type="submit" disabled={{this.busy}}>Tạo giải từ mẫu</button><button class="btn" type="button" {{on "click" this.toggleCopy}}>Bỏ qua</button></div>
        </form>
      {{/if}}
      {{#if this.creating}}
        <TournamentForm @pond={{@model.manager_pond}} @onSave={{this.save}} @onCancel={{this.cancelForm}} @busy={{this.busy}} />
      {{else if this.editing}}
        <TournamentForm @item={{this.item}} @onSave={{this.save}} @onCancel={{this.cancelForm}} @busy={{this.busy}} />
      {{else if this.item.is_live}}
        <LiveBoard @item={{this.item}} @managerPondId={{this.managerPondId}} @initialSeat={{@model.seat}} @tv={{@model.tv}} @paused={{this.preview}} @onEdit={{this.openEdit}} />
      {{else if this.item}}
        <div class="sorae-hero">
          <div class="sorae-status" data-status={{this.item.status}}>{{this.item.status_label}}</div>
          <div class="sorae-brand-row">
            {{#if this.item.pond_logo.url}}<img src={{this.item.pond_logo.url}} alt="Logo hồ câu" />{{/if}}
            {{#if this.item.event_logo.url}}<img src={{this.item.event_logo.url}} alt="Logo giải câu" />{{/if}}
            <div><h1>{{this.item.title}}</h1>
              <p class="sorae-location">{{#if this.item.pond_path}}<a href={{this.item.pond_path}}>{{this.item.pond_name}}</a>{{else}}{{this.item.pond_name}}{{/if}} · {{this.item.address}}</p>
              {{#if this.item.share_path}}<ShareTournament @id={{this.item.id}} @path={{this.item.share_path}} @title={{this.item.title}} />{{/if}}
            </div>
          </div>
          <div class="sorae-hero-grid">
            {{#if this.item.display.schedule}}<div><span>Thời gian bắt đầu</span><strong>{{this.item.starts_label}}</strong></div>{{/if}}
            {{#if this.item.display.schedule}}<div><span>Kết thúc</span><strong>{{this.item.ends_label}}</strong></div>{{/if}}
            {{#if this.item.display.location}}<div><span>Hình thức</span><strong>{{this.item.fishing_type}}</strong></div>{{/if}}
            {{#if this.item.display.location}}<div><span>Lệ phí</span><strong class="sorae-fee-text">{{this.item.fee_label}}</strong></div>{{/if}}
            {{#if this.item.display.booked}}<div><span>Đã xác nhận</span><strong>{{this.item.approved_count}} / {{this.item.capacity}} cần thủ</strong></div>{{/if}}
            {{#if this.item.owner_info}}<div><span>Người tổ chức</span><a class="sorae-owner" href={{this.item.owner_info.path}}>{{#if this.item.owner_info.avatar_url}}<img src={{this.item.owner_info.avatar_url}} alt="" loading="lazy"/>{{/if}}<strong>@{{this.item.owner_info.username}}</strong></a></div>{{/if}}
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
          {{#if this.item.display.rules}}<article class="sorae-panel"><h2>Điều lệ thi đấu</h2><RulesContent @plain={{this.item.rules}} @blocks={{this.item.rules_blocks}} @html={{this.item.rules_html}} /></article>{{/if}}
          {{#if this.item.display.awards}}<article class="sorae-panel"><h2>Giải thưởng</h2><RulesContent @plain={{if this.item.prizes this.item.prizes "Chủ giải chưa công bố."}} @html={{this.item.prizes_html}} /></article>{{/if}}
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
              {{#if this.item.is_finished}}<button class="btn" type="button" disabled={{this.busy}} {{on "click" (fn this.transition "reopened")}}>Mở lại giải</button>{{/if}}
              {{#if this.item.can_cancel}}<button class="btn btn-danger" type="button" disabled={{this.busy}} {{on "click" (fn this.transition "cancelled")}}>Hủy giải</button>{{/if}}
            </div>
            {{#if this.item.is_open}}
              <p class="sorae-note">Chủ hồ thêm tài khoản cần thủ, sau đó duyệt và bốc thăm. Thu phí tại Manager theo ô đã bốc.</p>
              <form class="sorae-score-form" {{on "submit" this.addRegistration}}><label>Tài khoản Sorae<input name="username" required maxlength="100" placeholder="@username" /></label><label>Trạng thái<select name="decision"><option value="pending">Chờ duyệt</option><option value="approved">Duyệt ngay</option></select></label><button class="btn btn-primary" type="submit" disabled={{this.busy}}>+ Thêm cần thủ</button></form>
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
                        {{#if r.can_manual_cancel}}<button type="button" class="btn" disabled={{this.busy}} {{on "click" (fn this.cancelRegistration r.id)}}>Hủy đăng ký</button>{{/if}}
                        {{#if r.can_decide}}
                          <div class="sorae-actions">
                            <button class="btn btn-primary" disabled={{this.busy}} type="button" {{on "click" (fn this.decide r.id "approved")}}>Duyệt</button>
                            <button class="btn" disabled={{this.busy}} type="button" {{on "click" (fn this.decide r.id "rejected")}}>Từ chối</button>
                          </div>
                        {{else if r.can_score}}
                          <form class="sorae-score-form" {{draftForm this.draftScope r.id}} {{on "submit" (fn this.score r.id)}}>
                            <label>Gram<input name="weight_grams" type="number" required min="0" max="1000000" step="1" value={{r.weight_grams}} /></label>
                            <label>Số cá<input name="fish_count" type="number" required min="0" max="100000" step="1" value={{r.fish_count}} /></label>
                            {{#if r.needs_reason}}<label>Lý do chỉnh sửa<input name="reason" required minlength="3" maxlength="200" /></label>{{/if}}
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

        {{#if this.item.can_manage}}<ChangeLog @entries={{this.item.change_logs}} />{{/if}}
        <TournamentMedia @data={{this.item}} @manage={{this.item.can_manage}} @onRefresh={{this.reloadMedia}} />
        {{#if this.item.display.seats}}{{#if this.item.drawn}}
          <article class="sorae-panel">
            <h2>Vị trí câu đã bốc thăm</h2>
            <div class="sorae-seat-grid">
              {{#each this.item.participants as |p|}}
                <div class="sorae-seat"><strong>{{p.seat}}</strong><span>@{{p.username}}</span></div>
              {{/each}}
            </div>
          </article>
        {{/if}}
        {{/if}}{{#if this.item.display.ranking}}{{#if this.item.is_finished}}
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
        {{/if}}
      {{else}}
        {{#if @model.trash}}
          <div class="sorae-list-header"><h1>Giải đấu đã xóa</h1><p>Khôi phục trong vòng 15 ngày trước khi hệ thống tự động xóa vĩnh viễn.</p></div>
          <div class="sorae-list">{{#each this.items key="id" as |t|}}<article class="sorae-card"><h2>{{t.title}}</h2><p>{{t.pond_name}} · {{t.deleted_label}} · Còn {{t.trash_days_left}} ngày · Hạn {{t.purge_label}}</p><button type="button" class="btn" disabled={{this.busy}} {{on "click" (fn this.restoreTournament t.id t.title)}}>Khôi phục</button></article>{{else}}<p>Thùng rác trống.</p>{{/each}}</div>
        {{else}}
          <header class="sorae-list-header sorae-directory-header sorae-directory-compact-header" data-manager={{this.managerContext}}>
            {{#if @model.author}}
              <div class="sorae-author-heading">{{#if @model.author.avatar_url}}<img src={{@model.author.avatar_url}} alt=""/>{{/if}}<div><h1>@{{@model.author.username}}</h1><a href={{@model.author.profile_path}}>Xem hồ sơ thành viên</a></div></div>
            {{else if @model.mine}}<h1>Chương trình của tôi</h1>
            {{else if @model.pond_name}}<h1>{{@model.pond_name}}</h1><p>{{@model.pond_address}}</p>
            {{else}}<h1>Sorae Trực Tiếp</h1><p>Giải đấu, Rung &amp; quà và hoạt động hồ câu.</p>{{/if}}
            <div class="sorae-directory-counts" aria-label="Lọc theo trạng thái">{{#each this.totals as |t|}}<a href={{t.link}} data-active={{t.active}}><span>{{t.label}}</span><strong>{{t.count}}</strong></a>{{/each}}</div>
            <form class="sorae-directory-filter" {{on "submit" this.filterList}}>
              <label>Tìm chương trình<input name="q" type="search" value={{@model.q}} maxlength="120" placeholder="Tên giải, hồ câu, Username"/></label>
              <label>Ngày tổ chức<input name="day" type="date" value={{@model.day}}/></label>
              <button class="btn btn-primary" type="submit">Tìm kiếm</button>
            </form>
            <nav class="sorae-directory-kinds" aria-label="Loại chương trình">{{#each this.kinds as |k|}}<a class="btn" data-active={{k.active}} href={{k.link}}>{{k.label}}</a>{{/each}}</nav>
            <div class="sorae-actions"><a href={{this.todayLink}}>Hôm nay</a><a href={{this.allLink}}>Xóa bộ lọc</a>{{#if @model.pond_name}}<a href={{this.pondLink}}>Tất cả ngày</a><TournamentQR @path={{this.pondLink}} @label="hồ câu" />{{/if}}{{#if @model.logged_in}}<a class="btn" href={{this.mineLink}}>Chương trình của tôi</a>{{/if}}</div>
          </header>
          <div class="sorae-list sorae-directory-grid" data-manager={{this.managerContext}} aria-label="Danh sách chương trình">
            {{#each this.directoryItems key="id" as |t|}}
              <article class="sorae-card sorae-directory-card sorae-directory-compact">
                <div class="sorae-directory-summary">
                  {{#if t.logo}}<img class="sorae-directory-logo" src={{t.logo}} alt="" loading="lazy"/>
                  {{else}}<span class="sorae-directory-logo sorae-directory-initials" aria-hidden="true">{{t.initials}}</span>{{/if}}
                  <div class="sorae-directory-content">
                    <div class="sorae-directory-badges">
                      <span class="sorae-status" data-status={{t.statusBucket}}>{{t.status_label}}</span>
                      {{#if t.privateLabel}}<span class="sorae-directory-private">{{t.privateLabel}}</span>{{/if}}
                    </div>
                    <h3><a class="sorae-directory-main-link" href={{t.link}}>{{t.title}}</a></h3>
                    {{#if t.pond_name}}<p class="sorae-location">{{#if t.pond_path}}<a class="sorae-directory-secondary-link" href={{t.pond_path}}>{{t.pond_name}}</a>{{else}}{{t.pond_name}}{{/if}}</p>{{/if}}
                    {{#if t.owner_info}}<a class="sorae-owner sorae-directory-secondary-link" href={{t.owner_info.path}}>{{#if t.owner_info.avatar_url}}<img src={{t.owner_info.avatar_url}} alt="" loading="lazy"/>{{/if}}<span>@{{t.owner_info.username}}</span></a>{{/if}}
                    {{#if this.managerContext}}{{#if t.display.schedule}}<div class="sorae-directory-dates"><span>◷ Bắt đầu <strong>{{t.starts_label}}</strong></span><span>◷ Kết thúc dự kiến <strong>{{t.ends_label}}</strong></span>{{#if t.remainingLabel}}<span>{{t.remainingLabel}}</span>{{/if}}</div>{{/if}}{{else}}{{#if t.scheduleTime}}<p class="sorae-directory-time">{{t.scheduleTime}}{{#if t.remainingLabel}} · {{t.remainingLabel}}{{/if}}</p>{{else if t.remainingLabel}}<p class="sorae-directory-time">{{t.remainingLabel}}</p>{{/if}}{{/if}}
                  </div>
                  {{#if this.managerContext}}{{#if t.can_manage}}<a class="btn btn-primary sorae-directory-manage-btn" href={{t.manageLink}}>⚙ Điều hành</a>{{/if}}{{/if}}
                  {{#if t.hasActions}}
                    <details class="sorae-directory-menu" name="sorae-card-actions">
                      <summary aria-label="Thao tác chương trình" title="Thao tác chương trình">⋯</summary>
                      <div class="sorae-directory-menu-panel" {{on "click" this.closeDirectoryMenu}}>
                        {{#if t.share_path}}<button class="btn" type="button" {{on "click" (fn this.shareCard t.share_path t.title)}}>Chia sẻ</button>{{/if}}
                        {{#if t.can_manage}}{{#if t.isLiveCard}}<a class="btn" href={{t.manageLink}}>Điều hành</a>{{/if}}{{/if}}
                        {{#if t.can_delete}}
                          <button type="button" class="btn" disabled={{this.busy}} {{on "click" (fn this.openCopyFromList t)}}>Sao chép</button>
                          <button type="button" class="btn btn-danger" disabled={{this.busy}} {{on "click" (fn this.deleteTournament t.id t.title)}}>Xóa</button>
                        {{/if}}
                      </div>
                    </details>
                  {{/if}}
                </div>
                <div class="sorae-directory-foot">
                  {{#if t.display.booked}}<span aria-label="Số ô đã đặt">{{t.approved_count}}{{#if t.display.capacity}}/{{t.capacity}}{{/if}} ô</span>{{/if}}
                  {{#if t.display.fish_count}}{{#if t.hasWeighCount}}<span>{{t.weigh_count}} cá</span>{{/if}}{{/if}}
                  {{#if this.managerContext}}{{#if t.display.booked}}{{#if t.display.capacity}}<progress class="sorae-directory-occupancy" aria-label="Số ô đã đặt" max={{t.capacity}} value={{t.occupancyProgress}}></progress>{{/if}}{{/if}}{{/if}}
                  <span class="sorae-directory-kind">{{t.kindLabel}}</span>
                  <span class="sorae-directory-chevron" aria-hidden="true">›</span>
                </div>
              </article>
            {{else}}<div class="sorae-empty"><h2>Không tìm thấy chương trình phù hợp</h2><a href="/giai-dau">Xem tất cả chương trình</a></div>{{/each}}
          </div>
        {{/if}}
        <nav class="sorae-pagination" aria-label="Phân trang">
          {{#if this.previousPage}}<a class="btn" href={{this.previousPage}}>Trang trước</a>{{/if}}
          {{#if this.nextPage}}<a class="btn" href={{this.nextPage}}>Trang sau</a>{{/if}}
        </nav>
      {{/if}}
      </div>
    </section>
  </template>
}
