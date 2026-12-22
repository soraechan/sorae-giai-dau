import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class SoraeTournamentsRoute extends DiscourseRoute {
  queryParams = { access: { refreshModel: true },
    id: { refreshModel: true },
    page: { refreshModel: true },
    tv: { refreshModel: true },
    day: { refreshModel: true },
    pond: { refreshModel: true },
    kind: { refreshModel: true },
    trash: { refreshModel: true },
  };

  model({ access, id, page, tv, trash, pond, kind, day }) {
    if (id && /^\d+$/.test(id)) {
      return ajax(`/giai-dau/${id}.json`, {data:{access, tv:tv?"true":"false"}}).then((item) => ({ item, tv: tv === true || tv === "true" || tv === "1" }));
    }
    return ajax("/giai-dau/list.json", { data: { page, pond, kind, day, trash: trash === true || trash === "true" ? "true" : "false" } });
  }
}
