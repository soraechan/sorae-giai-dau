import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class SoraePondTournamentRoute extends DiscourseRoute {
  queryParams = { tv: { refreshModel: true } };
  model({ pond_slug, tournament_id, tv }) {
    return ajax("/giai-dau/" + encodeURIComponent(pond_slug) + "/" + encodeURIComponent(tournament_id) + ".json")
      .then((item) => ({ item, tv: tv === true || tv === "true" || tv === "1" }));
  }
}
