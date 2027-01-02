import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";

export default class ChangeLog extends Component {
  @tracked query="";
  @tracked page=1;
  get rows(){
    return (this.args.entries||[]).map((e,i)=>{
      if(this.args.seatEvents)return {...e,key:e.id||i,action:e.label,time:e.time_label,summary:"Ô "+e.seat+(e.target_seat?" → Ô "+e.target_seat:"")+(e.angler_label?" · "+e.angler_label:"")+(e.session_end_label?" · Hết ca "+e.session_end_label:""),changes:[]};
      const changes=e.changes||[];
      const summary=changes.filter(c=>["Ô câu","Số cá","Trọng lượng","Loại cá"].includes(c.label)).map(c=>c.label+": "+(c.detail||c.after||"—")).join(" · ");
      return {...e,key:e.id||i,summary};
    }).filter(e=>[e.time,e.actor,e.action,e.summary,e.reason,...e.changes?.map(c=>[c.label,c.detail,c.before,c.after].join(" "))||[]].join(" ").toLocaleLowerCase("vi").includes(this.query.trim().toLocaleLowerCase("vi")));
  }
  get pages(){return Math.max(1,Math.ceil(this.rows.length/10));}
  get currentPage(){return Math.min(this.page,this.pages);}
  get visible(){return this.rows.slice((this.currentPage-1)*10,this.currentPage*10);}
  get atStart(){return this.currentPage<=1;}
  get atEnd(){return this.currentPage>=this.pages;}
  @action search(e){this.query=e.target.value;this.page=1;}
  @action turn(delta){this.page=Math.max(1,Math.min(this.pages,this.currentPage+delta));}
  <template>
    <details class="sorae-change-log sl052-audit">
      <summary>{{if @seatEvents "Nhật ký ca câu (20 gần nhất)" "🕒 Nhật ký thao tác (50 gần nhất)"}}</summary>
      <label>Tìm nhật ký<input type="search" value={{this.query}} {{on "input" this.search}} placeholder="Ô, thao tác, người thực hiện…" /></label>
      {{#each this.visible key="key" as |entry|}}
        {{#if @seatEvents}}
          <article class="sl052-audit-line"><strong>{{entry.action}} · {{entry.summary}}</strong><small>{{entry.time}}{{#if entry.actor}} · @{{entry.actor}}{{/if}}</small></article>
        {{else}}
          <details class="sl052-audit-entry">
            <summary><span><strong>{{entry.action}}</strong>{{#if entry.summary}}<span class="sl052-audit-summary">{{entry.summary}}</span>{{/if}}<small>{{entry.time}} · @{{entry.actor}}</small></span></summary>
            {{#if entry.reason}}<p>Lý do: {{entry.reason}}</p>{{/if}}
            <ul>{{#each entry.changes as |change|}}
              <li><b>{{change.label}}</b>
                {{#if change.detail}}<span class="sl-audit-detail">{{change.detail}}</span>
                {{else if change.has_before}}<div class="sl-audit-values"><span class="sl-audit-before">{{change.before}}</span><span aria-hidden="true">→</span><span class="sl-audit-after">{{change.after}}</span></div>
                {{else if change.has_after}}<span class="sl-audit-detail">{{change.after}}</span>{{/if}}
              </li>{{else}}<li>Đã thực hiện thao tác.</li>{{/each}}</ul>
          </details>
        {{/if}}
      {{else}}<p>Không có nhật ký phù hợp.</p>{{/each}}
      <div class="sl052-audit-pager"><button type="button" class="sl-btn" disabled={{this.atStart}} {{on "click" (fn this.turn -1)}}>‹ Trước</button><small>{{this.currentPage}} / {{this.pages}} · {{this.rows.length}} lượt</small><button type="button" class="sl-btn" disabled={{this.atEnd}} {{on "click" (fn this.turn 1)}}>Sau ›</button></div>
    </details>
  </template>
}
