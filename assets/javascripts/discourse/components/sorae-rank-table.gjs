import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";

export default class RankTable extends Component {
  @tracked limit=5;
  @tracked all=false;
  @tracked collapsed=false;
  get options(){return [3,5,10].map(n=>({n,selected:n===this.limit}));}
  get rows(){return this.all?this.args.rows:this.args.rows.slice(0,this.limit);}
  get more(){return this.args.rows.length>this.limit;}
  @action changeLimit(e){this.limit=Number(e.target.value);this.all=false;}
  @action toggleAll(){this.all=!this.all;}
  @action toggle(){this.collapsed=!this.collapsed;}
  <template>
    <div class="sl-rank-group">
      <div class="sl-rank-toolbar">
        {{#if @heading}}<h3>{{@heading}}</h3>{{/if}}
        <span class="sl-muted">{{@rows.length}} kết quả</span>
        <div class="sl-compact-controls">
          <select aria-label="Số hạng hiển thị" {{on "change" this.changeLimit}}>{{#each this.options as |option|}}<option value={{option.n}} selected={{option.selected}}>Top {{option.n}}</option>{{/each}}</select>
          <button class="sl-btn" type="button" aria-expanded={{if this.collapsed false true}} {{on "click" this.toggle}}>{{if this.collapsed "Mở" "Thu gọn"}}</button>
        </div>
      </div>
      {{#unless this.collapsed}}
        <div class="sl-table-wrap"><table class="sl-table sl-rank-table"><thead><tr><th>Hạng</th><th>Ô</th>{{#if @count}}<th>Cá đủ điều kiện</th>{{else}}<th>Trọng lượng</th><th>Giờ cân</th>{{/if}}</tr></thead>
          <tbody>{{#each this.rows as |r|}}<tr data-rank={{r.rank}} data-latest={{r.latest}}><td><span class="sl-ranking-medal">{{r.rankLabel}}</span></td><td><strong>Ô {{r.seat}}{{#if r.public_angler}} · {{r.public_angler}}{{/if}}</strong>{{#if r.latest}}<small class="sl-latest-chip">{{r.latestLabel}}</small>{{/if}}</td>{{#if @count}}<td>{{r.fish_count}} con</td>{{else}}<td class="sl-weight">{{r.weight_label}}</td><td>{{r.clock}}</td>{{/if}}</tr>{{else}}<tr><td colspan={{if @count "3" "4"}}>Chưa có kết quả.</td></tr>{{/each}}</tbody>
        </table></div>
        {{#if this.more}}<button type="button" class="sl-btn" {{on "click" this.toggleAll}}>{{if this.all "Thu gọn danh sách" "Xem tất cả"}}</button>{{/if}}
      {{/unless}}
    </div>
  </template>
}
