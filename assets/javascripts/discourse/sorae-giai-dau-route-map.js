export default function () {
  this.route("sorae-giai-dau", { path: "/giai-dau" });
  this.route("sorae-ho-cau", { path: "/giai-dau/:tournament_slug" });
  this.route("sorae-giai-cua-ho", { path: "/giai-dau/:pond_slug/:tournament_id" });
}
