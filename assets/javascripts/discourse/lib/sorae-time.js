import { modifier } from "ember-modifier";

// Keep the original input for FormData, validation, tracked actions and drafts.
export const timeFields = modifier((source) => {
  const panel=document.createElement("span");
  panel.className="st-time";
  const date=document.createElement("input");
  date.type="date";
  date.lang="vi";
  date.setAttribute("aria-label","Ngày (giờ Việt Nam)");
  const select=(count,label)=>{
    const node=document.createElement("select");
    node.setAttribute("aria-label",label);
    node.add(new Option(label,""));
    for(let i=0;i<count;i++){
      const v=String(i).padStart(2,"0");
      node.add(new Option(v,v));
    }
    return node;
  };
  const hour=select(24,"Giờ"), minute=select(60,"Phút");
  panel.append(date,hour,minute);
  const quick=document.createElement("span");
  quick.className="st-quick";
  const original=source.required;
  source.hidden=true;
  source.required=false;
  source.after(panel);
  const form=source.form;
  const partner=()=>source.form?.elements.namedItem("ends_at");
  function sync(){
    const [d="",t=""]=source.value.split("T");
    date.value=d;hour.value=t.slice(0,2);minute.value=t.slice(3,5);
    validate();
  }
  function validate(){
    date.required=hour.required=minute.required=original||Boolean(date.value||hour.value||minute.value);
    const start=source.form?.elements.namedItem("starts_at")?.value;
    const diff=source.name==="ends_at"&&start&&source.value?
      (Date.parse(source.value+"+07:00")-Date.parse(start+"+07:00"))/60000:null;
    minute.setCustomValidity(diff!==null&&diff<=0?"Giờ kết thúc phải sau giờ bắt đầu.":"");
    note.textContent=diff>0?"Thời lượng "+Math.floor(diff/60)+" giờ "+diff%60+" phút":"";
  }
  const note=document.createElement("small");
  panel.append(quick,note);
  function commit(){
    if(hour.value&&!minute.value)minute.value="00";
    const old=source.value.slice(0,10);
    source.value=date.value&&hour.value&&minute.value?date.value+"T"+hour.value+":"+minute.value:"";
    if(source.name==="starts_at"&&date.value&&partner()&&(!partner().value||partner().value.slice(0,10)===old)){
      const end=partner();
      end.value=date.value+"T"+(end.value.slice(11)||"21:00");
      end.dispatchEvent(new Event("input",{bubbles:true}));
    }
    validate();
    source.dispatchEvent(new Event("input",{bubbles:true}));
    source.dispatchEvent(new Event("change",{bubbles:true}));
  }
  for(const el of [date,hour,minute])el.onchange=commit;
  for(const h of (source.name==="starts_at"?["06","07","12","16","18"]:source.name==="ends_at"?["11","17","21"]:[])){
    const b=document.createElement("button");
    b.type="button";b.textContent=h+":00";
    b.onclick=()=>{hour.value=h;minute.value="00";commit();};
    quick.append(b);
  }
  const listen=e=>{
    if(e.target===source&&source.value)sync();
    else if(e.target.name==="starts_at")validate();
  };
  const restore=()=>requestAnimationFrame(sync);
  const observer=new MutationObserver(()=>{if(source.value)sync();});
  observer.observe(source,{attributes:true,attributeFilter:["value"]});
  form.addEventListener("input",listen);
  form.addEventListener("sorae-restore",restore);
  sync();
  return ()=>{observer.disconnect();form.removeEventListener("input",listen);form.removeEventListener("sorae-restore",restore);panel.remove();source.hidden=false;source.required=original;};
});
