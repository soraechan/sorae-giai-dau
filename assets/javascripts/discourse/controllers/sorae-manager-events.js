import Controller from "@ember/controller";
import { tracked } from "@glimmer/tracking";
export default class SoraeManagerEventsController extends Controller {
  queryParams = ["pond_id","id","seat","page","trash","kind","day","q","status","mine","create"];
  @tracked pond_id=null;
  @tracked id=null;
  @tracked seat=null;
  @tracked page=1;
  @tracked trash=false;
  @tracked mine=false;
  @tracked create=false;
  @tracked kind=null;
  @tracked day=null;
  @tracked q=null;
  @tracked status=null;
}
