import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class SoraePondRoute extends DiscourseRoute {
  queryParams = { page: { refreshModel: true } };
  model({ pond_slug, page }) {
    return ajax("/giai-dau/" + encodeURIComponent(pond_slug) + ".json", { data: { page } });
  }
}
