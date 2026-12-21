import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class SoraeTournamentSlugRoute extends DiscourseRoute {
  queryParams = { page: { refreshModel: true }, tv: { refreshModel: true } };

  model({ tournament_slug, page, tv }) {
    return ajax("/giai-dau/" + encodeURIComponent(tournament_slug) + ".json", { data: { page } })
      .then((data) => data.id ? { item: data, tv: tv === true || tv === "true" || tv === "1" } : data);
  }
}
