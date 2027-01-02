import { modifier } from "ember-modifier";
export const sectionNav = modifier(element=>{
  let frame=0;
  const links=()=>[...element.querySelectorAll('a[href^="#"]')];
  function update(){
    frame=0;
    const list=links().sort((a,b)=>(document.getElementById(a.hash.slice(1))?.getBoundingClientRect().top||0)-(document.getElementById(b.hash.slice(1))?.getBoundingClientRect().top||0)), threshold=element.getBoundingClientRect().bottom+24;
    let current=null;
    for(const a of list){
      const target=document.getElementById(a.hash.slice(1));
      if(target && target.getBoundingClientRect().top<=threshold)current=a;
    }
    current ||= list[0];
    for(const a of list)if(a===current)a.setAttribute("aria-current","location");else a.removeAttribute("aria-current");
  }
  function onScroll(){if(!frame)frame=requestAnimationFrame(update);}
  function onClick(e){
    const a=e.target.closest('a[href^="#"]');
    if(!a)return;
    const target=document.getElementById(a.hash.slice(1));if(!target)return;
    e.preventDefault();
    const top=target.getBoundingClientRect().top+window.scrollY-(element.offsetHeight+80);
    window.scrollTo({top:Math.max(0,top),behavior:window.matchMedia("(prefers-reduced-motion: reduce)").matches?"instant":"smooth"});
  }
  window.addEventListener("scroll",onScroll,{passive:true});window.addEventListener("resize",onScroll);element.addEventListener("click",onClick);
  const observer=new MutationObserver(onScroll);observer.observe(element,{childList:true,subtree:true});
  onScroll();
  return ()=>{observer.disconnect();window.removeEventListener("scroll",onScroll);window.removeEventListener("resize",onScroll);element.removeEventListener("click",onClick);cancelAnimationFrame(frame);};
});

// Scoped to the active board; a hidden management preview must never capture navigation.
export const continuousNav = modifier(element=>{
  const root=element.closest(".sorae-live");
  let frame=0;
  const tabs=()=>[...element.querySelectorAll("button[data-key]")];
  const target=key=>[...root.querySelectorAll("[data-owner-group]")].find(node=>node.dataset.ownerGroup===key&&node.getClientRects().length);
  function update(){
    frame=0;
    const bound=element.getBoundingClientRect().bottom+28;
    const rows=tabs().map(tab=>({tab,node:target(tab.dataset.key)})).filter(r=>r.node).sort((a,b)=>a.node.getBoundingClientRect().top-b.node.getBoundingClientRect().top);
    let active=rows[0]?.tab;
    for(const {tab,node} of rows)if(node.getBoundingClientRect().top<=bound)active=tab;
    for(const tab of tabs()){const current=tab===active;tab.setAttribute("aria-pressed",String(current));if(current)tab.setAttribute("aria-current","location");else tab.removeAttribute("aria-current");}
    if(active && (active.offsetLeft<element.scrollLeft||active.offsetLeft+active.offsetWidth>element.scrollLeft+element.clientWidth))element.scrollLeft=active.offsetLeft-element.offsetLeft;
  }
  function request(){if(!frame)frame=requestAnimationFrame(update);}
  function click(e){const tab=e.target.closest("button[data-key]");if(!tab)return;const node=target(tab.dataset.key);if(!node)return;const top=node.getBoundingClientRect().top+window.scrollY-element.offsetHeight-90;window.scrollTo({top:Math.max(0,top),behavior:window.matchMedia("(prefers-reduced-motion: reduce)").matches?"auto":"smooth"});}
  element.addEventListener("click",click);window.addEventListener("scroll",request,{passive:true});window.addEventListener("resize",request);
  const observer=new MutationObserver(request);observer.observe(root,{childList:true,subtree:true});request();
  return()=>{observer.disconnect();cancelAnimationFrame(frame);element.removeEventListener("click",click);window.removeEventListener("scroll",request);window.removeEventListener("resize",request);};
});
