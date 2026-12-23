// Tab-local drafts, never sent until the user presses Save. Do not store files.
import { getOwner } from "@ember/application";
import { modifier } from "ember-modifier";

const prefix = "sorae:0112:";
const states = new WeakMap();
export function scopeFor(component, tournamentId) {
  const user = getOwner(component)?.lookup("service:current-user");
  return user?.id ? prefix + user.id + ":" + (tournamentId || "new") : null;
}
export function readDraft(scope, key) {
  if (!scope || !key) return null;
  try {
    const value = JSON.parse(sessionStorage.getItem(scope + ":" + key));
    return value && Date.now() - value.time < 86400000 ? value.fields : null;
  } catch { return null; }
}
function removeDraft(scope,key) {
  try { if(scope && key) sessionStorage.removeItem(scope+":"+key); } catch { /* storage unavailable */ }
}
export function clearDraft(form) {
  const state=states.get(form);
  if(state) state.clear();
}
export function draftFields(form) {
  const result={};
  for(const el of form.elements) {
    if(!el.name || el.dataset.noDraft || ["file","button","submit","reset","password"].includes(el.type)) continue;
    if(el.type==="radio" && !el.checked) continue;
    if(el.type==="checkbox") result[el.name]=el.checked;
    else if(el.name==="rules_editor_json"){
      try { const blocks=JSON.parse(el.value).filter(b=>b.type!=="image" || !b.data);const value=JSON.stringify(blocks);if(value.length<=100000)result[el.name]=value; }catch{ /* invalid JSON */ }
    } else if(typeof el.value==="string" && el.value.length<=100000 && !el.value.includes("data:image/")) result[el.name]=el.value;
  }
  return result;
}
export function visibleEditor(root, force=false) {
  if(!root) return false;
  const isVisible=e=>e.getClientRects().length>0;
  return [...root.querySelectorAll("form[data-sorae-draft], .sorae-prize-photo-drawer[open], .sl-gift-admin[open], .sorae-media-manager[open]")].some(el=>
    isVisible(el) && (el.dataset.soraeDirty==="true" || (!force && (el.dataset.soraeDraft==="open" || el.contains(document.activeElement) || el.matches("details")))));
}
export const draftForm = modifier((form,[scope,key,always=false])=>{
  form.dataset.soraeDraft=always?"open":"normal";
  let dirty=false, restoring=false, stopped=false, pending=false;
  const status=document.createElement("div");
  status.className="sorae-draft-status";
  status.setAttribute("role","status");
  const message=document.createElement("span");
  const restore=document.createElement("button");
  restore.type="button";restore.className="btn btn-small";restore.textContent="Khôi phục bản nháp";
  const discard=document.createElement("button");
  discard.type="button";discard.className="btn btn-small";discard.textContent="Xóa bản nháp";
  status.append(message,restore,discard);(form.querySelector("[data-sorae-draft-slot]") || form).append(status);
  function show(text, canRestore=false, canDiscard=false) {
    message.textContent=text;restore.hidden=!canRestore;discard.hidden=!canDiscard;
    status.hidden=!text && !canRestore && !canDiscard;
  }
  const initial=readDraft(scope,key);
  show(initial?"Có bản nháp trên thiết bị (tối đa 24 giờ).":"",Boolean(initial),Boolean(initial));
  function save() {
    if(stopped||!dirty||restoring||!scope) return;
    try {
      sessionStorage.setItem(scope+":"+key,JSON.stringify({time:Date.now(),fields:draftFields(form)}));
      show("Đã lưu bản nháp trên thiết bị.",false,true);
    } catch { show("Không lưu được bản nháp trên thiết bị. Không tải lại trang."); }
  }
  function schedule() {
    if(restoring||stopped) return;
    dirty=true;form.dataset.soraeDirty="true";
    if(!pending){pending=true;queueMicrotask(()=>{pending=false;save();});}
  }
  const clear=()=>{dirty=false;delete form.dataset.soraeDirty;removeDraft(scope,key);show("");};
  states.set(form,{clear});
  function restoreFields() {
    const fields=readDraft(scope,key);
    if(!fields || !window.confirm("Khôi phục nội dung nháp? Nội dung đang nhập trong biểu mẫu này sẽ được thay thế."))return;
    restoring=true;
    // Allow components with tracked fields / rich editors to restore their own state.
    form.dispatchEvent(new CustomEvent("sorae-restore",{detail:fields}));
    function apply() {
      for(const el of form.elements) {
        if(!Object.hasOwn(fields,el.name)||el.dataset.noDraft||el.disabled||(["hidden","file","submit","button","password"].includes(el.type)&&!el.dataset.soraeDatetime))continue;
        const value=fields[el.name];
        if(el.type==="checkbox")el.checked=value===true;
        else if(el.type==="radio")el.checked=el.value===value;
        else if(typeof value==="string")el.value=value;
        el.dispatchEvent(new Event(el.tagName==="SELECT"||el.type==="checkbox"||el.type==="radio"?"change":"input",{bubbles:true}));
      }
    }
    apply();
    requestAnimationFrame(()=>{if(stopped)return;apply();restoring=false;schedule();});
  }
  restore.addEventListener("click",restoreFields);
  discard.addEventListener("click",()=>{if(window.confirm("Xóa bản nháp đã lưu? Nội dung đang hiển thị không bị xóa."))clear();});
  form.addEventListener("input",schedule);
  // Mark editing synchronously before the first composed character is committed.
  // Do not persist partial IME text until input/compositionend.
  const compositionStart=()=>{if(!restoring&&!stopped){dirty=true;form.dataset.soraeDirty="true";}};
  form.addEventListener("compositionstart",compositionStart);
  form.addEventListener("compositionend",schedule);
  form.addEventListener("change",schedule);
  const clicks=e=>{if(e.target.closest("[data-draft-change]") || (e.target.closest("button, [role=button]") && !e.target.closest(".sorae-draft-status")))schedule();};
  form.addEventListener("click",clicks);
  // Buttons in form editors change tracked hidden values (award list / formatted rules).
  const observer=new MutationObserver(records=>{
    if(dirty && !restoring && records.some(r=>r.target.matches?.('input[type="hidden"]'))) schedule();
  });
  observer.observe(form,{subtree:true,attributes:true,attributeFilter:["value"]});
  window.addEventListener("pagehide",save);
  const warn=e=>{if(dirty){save();e.preventDefault();e.returnValue="";}};
  window.addEventListener("beforeunload",warn);
  return ()=>{
    save();stopped=true;observer.disconnect();window.removeEventListener("pagehide",save);window.removeEventListener("beforeunload",warn);
    form.removeEventListener("input",schedule);form.removeEventListener("compositionstart",compositionStart);form.removeEventListener("compositionend",schedule);form.removeEventListener("change",schedule);form.removeEventListener("click",clicks);states.delete(form);status.remove();
  };
});
