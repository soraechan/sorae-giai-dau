import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class SoraeTournamentSlugRoute extends DiscourseRoute {
  queryParams = { access: { refreshModel: true }, page: { refreshModel: true }, tv: { refreshModel: true } };

  model({ access, tournament_slug, page, tv }) {
    return ajax("/giai-dau/" + encodeURIComponent(tournament_slug) + ".json", { data: { page, access, tv:tv?"true":"false" } })
      .then((data) => data.id ? { item: data, tv: tv === true || tv === "true" || tv === "1" } : data);
  }
}
