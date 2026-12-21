import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";

export default class SoraeTournamentsController extends Controller {
  queryParams = ["id", "page", "tv"];
  @tracked id = null;
  @tracked page = 1;
  @tracked tv = false;
}
