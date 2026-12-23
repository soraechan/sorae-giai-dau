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
  get value(){
    const raw=this.args.onChange ? this.args.value : (this.localValue??this.args.value);
    // A missing date (new events and optional timestamps) must not abort rendering.
    return typeof raw==="string"?raw:"";
  }
  get date(){return this.value.slice(0,10);}
  get hour(){return this.value.slice(11,13)||this.draftHour;}
  get minute(){return this.value.slice(14,16)||this.draftMinute;}
  get hourSelected(){return {["v"+this.hour]:true};}
  get minuteSelected(){return {["v"+this.minute]:true};}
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
    if(hidden)hidden.value=value;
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
      <select aria-label="Giờ (24 giờ)" {{on "change" (fn this.change "hour")}}>
        <option value="00" selected={{this.hourSelected.v00}}>00</option>
        <option value="01" selected={{this.hourSelected.v01}}>01</option>
        <option value="02" selected={{this.hourSelected.v02}}>02</option>
        <option value="03" selected={{this.hourSelected.v03}}>03</option>
        <option value="04" selected={{this.hourSelected.v04}}>04</option>
        <option value="05" selected={{this.hourSelected.v05}}>05</option>
        <option value="06" selected={{this.hourSelected.v06}}>06</option>
        <option value="07" selected={{this.hourSelected.v07}}>07</option>
        <option value="08" selected={{this.hourSelected.v08}}>08</option>
        <option value="09" selected={{this.hourSelected.v09}}>09</option>
        <option value="10" selected={{this.hourSelected.v10}}>10</option>
        <option value="11" selected={{this.hourSelected.v11}}>11</option>
        <option value="12" selected={{this.hourSelected.v12}}>12</option>
        <option value="13" selected={{this.hourSelected.v13}}>13</option>
        <option value="14" selected={{this.hourSelected.v14}}>14</option>
        <option value="15" selected={{this.hourSelected.v15}}>15</option>
        <option value="16" selected={{this.hourSelected.v16}}>16</option>
        <option value="17" selected={{this.hourSelected.v17}}>17</option>
        <option value="18" selected={{this.hourSelected.v18}}>18</option>
        <option value="19" selected={{this.hourSelected.v19}}>19</option>
        <option value="20" selected={{this.hourSelected.v20}}>20</option>
        <option value="21" selected={{this.hourSelected.v21}}>21</option>
        <option value="22" selected={{this.hourSelected.v22}}>22</option>
        <option value="23" selected={{this.hourSelected.v23}}>23</option>
      </select>
      <span aria-hidden="true">:</span>
      <select aria-label="Phút" {{on "change" (fn this.change "minute")}}>
        <option value="00" selected={{this.minuteSelected.v00}}>00</option>
        <option value="01" selected={{this.minuteSelected.v01}}>01</option>
        <option value="02" selected={{this.minuteSelected.v02}}>02</option>
        <option value="03" selected={{this.minuteSelected.v03}}>03</option>
        <option value="04" selected={{this.minuteSelected.v04}}>04</option>
        <option value="05" selected={{this.minuteSelected.v05}}>05</option>
        <option value="06" selected={{this.minuteSelected.v06}}>06</option>
        <option value="07" selected={{this.minuteSelected.v07}}>07</option>
        <option value="08" selected={{this.minuteSelected.v08}}>08</option>
        <option value="09" selected={{this.minuteSelected.v09}}>09</option>
        <option value="10" selected={{this.minuteSelected.v10}}>10</option>
        <option value="11" selected={{this.minuteSelected.v11}}>11</option>
        <option value="12" selected={{this.minuteSelected.v12}}>12</option>
        <option value="13" selected={{this.minuteSelected.v13}}>13</option>
        <option value="14" selected={{this.minuteSelected.v14}}>14</option>
        <option value="15" selected={{this.minuteSelected.v15}}>15</option>
        <option value="16" selected={{this.minuteSelected.v16}}>16</option>
        <option value="17" selected={{this.minuteSelected.v17}}>17</option>
        <option value="18" selected={{this.minuteSelected.v18}}>18</option>
        <option value="19" selected={{this.minuteSelected.v19}}>19</option>
        <option value="20" selected={{this.minuteSelected.v20}}>20</option>
        <option value="21" selected={{this.minuteSelected.v21}}>21</option>
        <option value="22" selected={{this.minuteSelected.v22}}>22</option>
        <option value="23" selected={{this.minuteSelected.v23}}>23</option>
        <option value="24" selected={{this.minuteSelected.v24}}>24</option>
        <option value="25" selected={{this.minuteSelected.v25}}>25</option>
        <option value="26" selected={{this.minuteSelected.v26}}>26</option>
        <option value="27" selected={{this.minuteSelected.v27}}>27</option>
        <option value="28" selected={{this.minuteSelected.v28}}>28</option>
        <option value="29" selected={{this.minuteSelected.v29}}>29</option>
        <option value="30" selected={{this.minuteSelected.v30}}>30</option>
        <option value="31" selected={{this.minuteSelected.v31}}>31</option>
        <option value="32" selected={{this.minuteSelected.v32}}>32</option>
        <option value="33" selected={{this.minuteSelected.v33}}>33</option>
        <option value="34" selected={{this.minuteSelected.v34}}>34</option>
        <option value="35" selected={{this.minuteSelected.v35}}>35</option>
        <option value="36" selected={{this.minuteSelected.v36}}>36</option>
        <option value="37" selected={{this.minuteSelected.v37}}>37</option>
        <option value="38" selected={{this.minuteSelected.v38}}>38</option>
        <option value="39" selected={{this.minuteSelected.v39}}>39</option>
        <option value="40" selected={{this.minuteSelected.v40}}>40</option>
        <option value="41" selected={{this.minuteSelected.v41}}>41</option>
        <option value="42" selected={{this.minuteSelected.v42}}>42</option>
        <option value="43" selected={{this.minuteSelected.v43}}>43</option>
        <option value="44" selected={{this.minuteSelected.v44}}>44</option>
        <option value="45" selected={{this.minuteSelected.v45}}>45</option>
        <option value="46" selected={{this.minuteSelected.v46}}>46</option>
        <option value="47" selected={{this.minuteSelected.v47}}>47</option>
        <option value="48" selected={{this.minuteSelected.v48}}>48</option>
        <option value="49" selected={{this.minuteSelected.v49}}>49</option>
        <option value="50" selected={{this.minuteSelected.v50}}>50</option>
        <option value="51" selected={{this.minuteSelected.v51}}>51</option>
        <option value="52" selected={{this.minuteSelected.v52}}>52</option>
        <option value="53" selected={{this.minuteSelected.v53}}>53</option>
        <option value="54" selected={{this.minuteSelected.v54}}>54</option>
        <option value="55" selected={{this.minuteSelected.v55}}>55</option>
        <option value="56" selected={{this.minuteSelected.v56}}>56</option>
        <option value="57" selected={{this.minuteSelected.v57}}>57</option>
        <option value="58" selected={{this.minuteSelected.v58}}>58</option>
        <option value="59" selected={{this.minuteSelected.v59}}>59</option>
      </select>
    </span>
  </template>
}
