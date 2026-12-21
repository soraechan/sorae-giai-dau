import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class SoraeTournamentsRoute extends DiscourseRoute {
  queryParams = {
    id: { refreshModel: true },
    page: { refreshModel: true },
  };

  model({ id, page }) {
    if (id && /^\d+$/.test(id)) {
      return ajax(`/giai-dau/${id}.json`).then((item) => ({ item }));
    }
    return ajax("/giai-dau/list.json", { data: { page } });
  }
}
