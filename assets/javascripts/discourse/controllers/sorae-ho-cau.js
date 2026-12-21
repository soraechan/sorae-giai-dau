import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";

export default class SoraeTournamentSlugController extends Controller {
  queryParams = ["page", "tv"];
  @tracked page = 1;
  @tracked tv = false;
}
