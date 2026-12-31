const assert=require("node:assert/strict"),fs=require("node:fs");
const root="assets/javascripts/discourse/components/";
const board=fs.readFileSync(root+"sorae-live-board.gjs","utf8");
const entries=fs.readFileSync(root+"sorae-competition-entries.gjs","utf8");
const gift=fs.readFileSync(root+"sorae-gifts.gjs","utf8");
const controller=fs.readFileSync("app/controllers/sorae_tournaments/tournaments_controller.rb","utf8");
const privacy=fs.readFileSync("app/models/sorae_tournaments/visibility.rb","utf8");
assert.equal((board.match(/<CompetitionEntries /g)||[]).length,1);
assert.ok(board.indexOf("<CompetitionEntries ")<board.indexOf("Sơ đồ {{#if"));
assert.ok(board.indexOf('id="sorae-roster-section"')<board.lastIndexOf("{{#unless this.data.competition}}",board.indexOf("Sơ đồ {{#if")));
for(const id of ["lock","registration","attendance","draw","receive","public","list"]){
  assert.ok(entries.includes('id="sorae-competition-'+id+'"'));
  assert.ok(entries.includes('(fn this.openSection "sorae-competition-'+id+'")'));
}
assert.ok(board.includes("historyLimit=10"));
assert.ok(board.includes("sl-owner-fish-v47")&&board.includes("sl-public-fish-v47"));
assert.ok(board.includes("{{this.fee}}")&&board.includes("RulesContent @plain={{this.data.rules}}"));
const aggregate=controller.split("def public_gift_groups")[1].split("def gift_detail")[0];
assert.match(aggregate,/grants\.select\(&:approved\)\.group_by/);
assert.match(aggregate,/\[g.seat, session, g.title_label, g.reward_label\]/);
assert.match(aggregate,/quantity: rows.size/);
assert.match(aggregate,/pending_delivery: rows.size - delivered/);
assert.match(aggregate,/flags\["sessions"\] && flags\["schedule"\]/);
assert.doesNotMatch(aggregate,/\.last\(50\)|session_key:|recipient:|visit_id:/);
assert.match(privacy,/g.delete\(:public_groups\) unless f\["gift_history"\] && f\["gift_stock"\] && f\["seats"\]/);
assert.match(gift,/gift.publicGroups/);assert.match(gift,/gift.latestGrants/);
console.log("PASS 047: owner navigation, roster location, full approved gift aggregation and privacy contract, old details, price/rules and journal");
