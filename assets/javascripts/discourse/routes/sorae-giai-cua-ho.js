import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class SoraePondTournamentRoute extends DiscourseRoute {
  queryParams = { access: { refreshModel: true }, tv: { refreshModel: true } };
  model({ access, pond_slug, tournament_id, tv }) {
    return ajax("/giai-dau/" + encodeURIComponent(pond_slug) + "/" + encodeURIComponent(tournament_id) + ".json", {data:{access,tv:tv?"true":"false"}})
      .then((item) => ({ item, tv: tv === true || tv === "true" || tv === "1" }));
  }
}
