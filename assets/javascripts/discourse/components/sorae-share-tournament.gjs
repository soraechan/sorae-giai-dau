import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import TournamentQR from "./sorae-tournament-qr";

export default class ShareTournament extends Component {
  @tracked copied = false;

  @action async share() {
    const url = new URL(this.args.path || "/giai-dau", window.location.origin);
    if (!this.args.path) { url.searchParams.set("id", this.args.id); }
    if (typeof navigator.share === "function") {
      try {
        await navigator.share({ title: this.args.title, url: url.href });
        return;
      } catch (e) {
        if (e?.name === "AbortError") { return; }
      }
    }
    try {
      await navigator.clipboard.writeText(url.href);
      this.copied = true;
    } catch {
      window.prompt("Sao chép đường dẫn giải câu:", url.href);
    }
  }

  <template>
    <button type="button" class={{if @compact "sl-btn sl-icon-btn" (if @live "sl-btn" "btn")}} aria-label="Chia sẻ giải câu" title={{if this.copied "Đã sao chép liên kết" "Chia sẻ giải câu"}} {{on "click" this.share}}>{{if @compact (if this.copied "✓ Đã chép" "🔗 Chia sẻ") (if this.copied "✓ Đã sao chép liên kết" "Chia sẻ giải câu")}}</button>
    <TournamentQR @path={{@path}} @id={{@id}} @live={{@live}} @compact={{@compact}} />
  </template>
}
