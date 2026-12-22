import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";
export default class SoraePondTournamentController extends Controller {
  queryParams = ["access", "tv"];
  @tracked access = null;
  @tracked tv = false;
}
