import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";
export default class SoraePondTournamentController extends Controller {
  queryParams = ["tv"];
  @tracked tv = false;
}
