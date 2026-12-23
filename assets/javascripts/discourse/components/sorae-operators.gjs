import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";
import { ajax } from "discourse/lib/ajax";

export default class SoraeOperators extends Component {
  @tracked members = [];
  @tracked matches = [];
  @tracked query = "";
  @tracked busy = false;
  @tracked message = "";
  @tracked error = "";
  @tracked open = false;
  sequence = 0;
  timer = null;
  get path(){return `/giai-dau/${this.args.item.id}/operators`;}
  willDestroy(){super.willDestroy();clearTimeout(this.timer);this.sequence++;}
  @action async toggle(e){
    this.open=e.target.open;
    if(!this.open){this.sequence++;clearTimeout(this.timer);return;}
    this.error="";
    try {const r=await ajax(this.path+".json");if(!this.isDestroying)this.members=r.operators||[];}
    catch(e){this.setError(e);}
  }
  setError(e){if(!this.isDestroying)this.error=e?.jqXHR?.responseJSON?.errors?.join(". ")||"Không thực hiện được. Kiểm tra quyền và kết nối.";}
  @action input(e){
    this.query=e.target.value;this.matches=[];clearTimeout(this.timer);
    const seq=++this.sequence,q=this.query.trim();
    if(q.replace(/^@/,"").length<2)return;
    this.timer=setTimeout(async()=>{
      try {const r=await ajax(`/giai-dau/${this.args.item.id}/operator-search.json`,{data:{q}});if(seq===this.sequence&&!this.isDestroying)this.matches=r.users||[];}
      catch(e){if(seq===this.sequence)this.setError(e);}
    },250);
  }
  @action choose(username){this.query=username;this.matches=[];this.sequence++;}
  @action async grant(e){
    e.preventDefault();
    const username=this.query.trim().replace(/^@/,"");
    if(!username||this.busy||!window.confirm(`Cấp quyền điều hành cho @${username}?`))return;
    this.busy=true;this.error="";this.message="";this.sequence++;clearTimeout(this.timer);
    try {
      const r=await ajax(this.path+".json",{type:"POST",data:{username}});
      if(this.isDestroying)return;
      this.members=r.operators||[];this.query="";this.matches=[];
      this.message=r.notified===false?"Đã cấp quyền. Không gửi được thông báo; hãy gửi đường dẫn cho thành viên.":"Đã cấp quyền điều hành.";
    }catch(e){this.setError(e);}finally{if(!this.isDestroying)this.busy=false;}
  }
  @action async revoke(user){
    if(this.busy||!window.confirm(`Thu hồi quyền của @${user.username}?`))return;
    this.busy=true;this.error="";this.message="";
    try {const r=await ajax(this.path+"/"+user.id+".json",{type:"DELETE"});if(!this.isDestroying){this.members=r.operators||[];this.message="Đã thu hồi quyền.";}}
    catch(e){this.setError(e);}finally{if(!this.isDestroying)this.busy=false;}
  }
  <template>
    <details class="sorae-panel sorae-operators" {{on "toggle" this.toggle}}>
      <summary>👥 Người đồng điều hành</summary>
      <p class="sorae-note">Thành viên được cấp quyền điều hành chương trình này, không có quyền đổi quyền riêng tư, cấp quyền, sao chép, lịch tự tạo giải hoặc xóa giải.</p>
      <div class="sorae-operator-list">
        {{#each this.members key="id" as |m|}}
          <div class="sorae-operator-row">
            {{#if m.avatar_url}}<img src={{m.avatar_url}} alt="" width="32" height="32" />{{/if}}
            <strong>@{{m.username}}</strong>
            <button class="btn btn-danger" type="button" disabled={{this.busy}} {{on "click" (fn this.revoke m)}}>Gỡ quyền</button>
          </div>
        {{else}}<p class="sorae-note">Chưa có người đồng điều hành.</p>{{/each}}
      </div>
      <form class="sorae-operator-form" {{on "submit" this.grant}}>
        <label>Username thành viên<input type="text" value={{this.query}} required maxlength="100" autocomplete="off" placeholder="Nhập Username" disabled={{this.busy}} {{on "input" this.input}} /></label>
        {{#if this.matches.length}}<div class="sorae-operator-list">{{#each this.matches key="id" as |m|}}<button type="button" class="btn sorae-operator-row" {{on "click" (fn this.choose m.username)}}>{{#if m.avatar_url}}<img src={{m.avatar_url}} alt="" width="28" height="28" />{{/if}}@{{m.username}}</button>{{/each}}</div>{{/if}}
        <button type="submit" class="btn btn-primary" disabled={{this.busy}}>+ Thêm người điều hành</button>
      </form>
      {{#if this.message}}<p role="status" class="sorae-note">{{this.message}}</p>{{/if}}
      {{#if this.error}}<p role="alert" class="sorae-error">{{this.error}}</p>{{/if}}
    </details>
  </template>
}
