import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";

export default class SoraeTournamentsController extends Controller {
  queryParams = ["id", "page", "tv", "trash", "pond", "kind", "day"];
  @tracked day = null;
  @tracked pond = null;
  @tracked kind = null;
  @tracked id = null;
  @tracked page = 1;
  @tracked tv = false;
  @tracked trash = false;
}
