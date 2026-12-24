import LiveBoard from "../components/sorae-live-board";
import { withPluginApi } from "discourse/lib/plugin-api";

export default {
  name: "sorae-giai-dau",
  initialize(container) {
    const settings = container.lookup("service:site-settings");
    if (!settings.sorae_giai_dau_bat) {
      return;
    }

    // Discourse passes a lookup-only container to this initializer.
    // Share only the component class, never user data, without registering it in Ember.
    globalThis[Symbol.for("vn.sorae.component.sorae-live-weigh-shared")] = LiveBoard;
    withPluginApi("1.2.0", (api) => {
      // The feature also remains accessible directly at /giai-dau.
      if (typeof api.addCommunitySectionLink === "function") {
        api.addCommunitySectionLink({
          name: "sorae-giai-dau",
          route: "sorae-giai-dau",
          title: "Giải đấu câu cá",
          text: "Giải đấu",
          icon: "trophy",
        });
      }
    });
  },
};
