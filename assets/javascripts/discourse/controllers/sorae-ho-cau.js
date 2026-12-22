import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";

export default class SoraeTournamentSlugController extends Controller {
  queryParams = ["access", "page", "tv"];
  @tracked page = 1;
  @tracked access = null;
  @tracked tv = false;
}
