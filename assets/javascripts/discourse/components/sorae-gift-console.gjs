import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { ajax } from "discourse/lib/ajax";
import Gifts from "./sorae-gifts";
import SpontaneousGifts from "./sorae-spontaneous-gifts";

export default class GiftConsole extends Component {
  @tracked data=null;
  @tracked error="";
  @tracked loading=false;
  constructor(owner,args){super(owner,args);this.reload();}
  @action async reload(){
    if(this.isDestroying||this.loading)return;
    this.loading=true;this.error="";
    try{
      const result=await ajax("/giai-dau/"+encodeURIComponent(this.args.programId)+".json",{data:{manager_pond_id:this.args.pondId}});
      if(!result.can_manage)throw new Error("Bạn không có quyền quản lý chương trình này.");
      if(!this.isDestroying)this.data=result;
    }catch(e){if(!this.isDestroying){this.error=e.jqXHR?.responseJSON?.errors?.join(" ")||e.message||"Không tải được quà.";this.data=null;}}
    finally{if(!this.isDestroying)this.loading=false;}
  }
  <template>
    <div class="sorae-giai-dau sorae-live sorae-gift-console">
      {{#if this.error}}<p class="sl-warning" role="alert">{{this.error}}</p><button type="button" class="sl-btn" {{on "click" this.reload}}>Tải lại</button>{{/if}}
      {{#if this.data}}
        <h3>{{this.data.title}}</h3>
        {{#if @visitId}}<p class="sl-muted">Quà của lượt câu #{{@visitId}}</p>{{/if}}
        <Gifts @data={{this.data}} @manage={{true}} @visitId={{@visitId}} @onRefresh={{this.reload}} />
        {{#unless @visitId}}<SpontaneousGifts @data={{this.data}} @manage={{true}} @onRefresh={{this.reload}} />{{/unless}}
      {{else if this.loading}}<p role="status">Đang tải chương trình quà…</p>{{/if}}
    </div>
  </template>
}
