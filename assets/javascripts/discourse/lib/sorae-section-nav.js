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
