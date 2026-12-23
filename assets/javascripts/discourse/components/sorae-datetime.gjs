import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { fn } from "@ember/helper";

const digits=n=>String(n).padStart(2,"0");
export default class SoraeDateTime extends Component {
  @tracked localValue=null;
  @tracked draftHour="00";
  @tracked draftMinute="00";
  get value(){return this.args.onChange ? (this.args.value||"") : (this.localValue??this.args.value??"");}
  get date(){return this.value.slice(0,10);}
  get hour(){return this.value.slice(11,13)||this.draftHour;}
  get minute(){return this.value.slice(14,16)||this.draftMinute;}
  get hours(){return Array.from({length:24},(_,i)=>({value:digits(i),selected:digits(i)===this.hour}));}
  get minutes(){return Array.from({length:60},(_,i)=>({value:digits(i),selected:digits(i)===this.minute}));}
  @action change(part,e){
    const date=part==="date"?e.target.value:this.date;
    const hour=part==="hour"?e.target.value:this.hour;
    const minute=part==="minute"?e.target.value:this.minute;
    this.draftHour=hour;this.draftMinute=minute;
    const value=date?date+"T"+hour+":"+minute:"";
    this.localValue=value;
    this.args.onChange?.({target:{value}});
    // Persist the canonical value before the form's input event reaches draft storage.
    const hidden=e.currentTarget.closest(".sorae-datetime").querySelector("input[type=hidden]");
    hidden.value=value;
  }
  @action restore(e){
    this.localValue=e.target.value;
    this.draftHour=this.localValue.slice(11,13)||"00";
    this.draftMinute=this.localValue.slice(14,16)||"00";
    this.args.onChange?.({target:{value:this.localValue}});
  }
  <template>
    <span class="sorae-datetime">
      <input type="hidden" data-sorae-datetime="true" name={{@name}} value={{this.value}} {{on "input" this.restore}} />
      <input type="date" aria-label="Ngày" value={{this.date}} required={{@required}} {{on "input" (fn this.change "date")}} />
      <select aria-label="Giờ (24 giờ)" {{on "change" (fn this.change "hour")}}>{{#each this.hours as |option|}}<option value={{option.value}} selected={{option.selected}}>{{option.value}}</option>{{/each}}</select>
      <span aria-hidden="true">:</span>
      <select aria-label="Phút" {{on "change" (fn this.change "minute")}}>{{#each this.minutes as |option|}}<option value={{option.value}} selected={{option.selected}}>{{option.value}}</option>{{/each}}</select>
    </span>
  </template>
}
