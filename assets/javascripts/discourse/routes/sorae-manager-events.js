import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class SoraeManagerEventsRoute extends DiscourseRoute {
  queryParams = Object.fromEntries(["pond_id","id","seat","page","trash","kind","day","q","status","mine","create"].map(k=>[k,{refreshModel:true}]));
  model({pond_id,id,seat,page,trash,kind,day,q,status,mine,create}) {
    if(!pond_id || !/^\d+$/.test(String(pond_id))) { window.location.assign("/quan-ly-ho-cau"); return; }
    const manager_pond_id=pond_id;
    if(id && /^\d+$/.test(String(id))) {
      return ajax(`/giai-dau/${id}.json`,{data:{manager_pond_id}}).then(item=>({item,manager_context:true,manager_pond:{id:pond_id},seat:Number(seat)||null,tv:false}));
    }
    return ajax("/giai-dau/list.json",{data:{manager_pond_id,page,trash:trash?"true":"false",kind,day,q,status,mine:mine?"true":"false"}}).then(data=>({...data,open_create:Boolean(create && data.can_create && !trash)}));
  }
}
