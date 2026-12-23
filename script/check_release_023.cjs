// Offline view-model tests plus source contract guards. The request spec must run in Discourse.
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const root=path.resolve(__dirname,".."),read=p=>fs.readFileSync(path.join(root,p),"utf8");
function model(file,klass){
  const code=read("assets/javascripts/discourse/components/"+file).replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
  return new Function("Component",code+";return "+klass+";")(class {constructor(args){this.args=args;}});
}
const Bulk=model("sorae-bulk-weight.gjs","BulkWeight");
const b=new Bulk({seat:{number:5}});
b.loadedSeat=5;b.open=true;b.fish=Array.from({length:8},(_,i)=>({id:i+1,weight_grams:i===0?2000:i===1?4000:null,bulk_selectable:true}));
b.selected=b.fish.map(r=>r.id);b.weight="26.5";
assert.equal(b.knownGrams,6000);assert.equal(b.missing,6);assert.equal(b.enteredGrams-b.knownGrams,20500);assert.equal(b.invalid,false);
b.selected=b.fish.slice(2).map(r=>r.id);b.weight="20.5";assert.equal(b.knownGrams,0);assert.equal(b.enteredGrams-b.knownGrams,20500);
b.selected=[1,2];b.weight="6";assert.equal(b.invalid,true);
b.selected=[1,2,3];b.weight="5";assert.equal(b.invalid,true);
b.weight="6";assert.equal(b.invalid,true);
b.weight="7";assert.equal(b.invalid,false);
b.args.seat.number=6;assert.equal(b.visible,false);
const Award=model("sorae-award-editor.gjs","SoraeAwardEditor");
const a=new Award({});a.add("most");let item=JSON.parse(a.payload).find(x=>x.kind==="most");assert.equal(item.species_scope,"all");assert.equal(item.min_weight_grams,0);
const old=new Award({categories:[{key:"most",kind:"most",species:"Cá chép"}]});item=JSON.parse(old.payload)[0];assert.equal(item.species_scope,"common");assert.equal(item.min_weight_grams,null);assert.equal(item.species,"Cá chép");
const ctrl=read("app/controllers/sorae_tournaments/tournaments_controller.rb"),bulk=read("app/models/sorae_tournaments/bulk_weight.rb"),vis=read("app/models/sorae_tournaments/visibility.rb");
assert.ok(ctrl.includes("t.bulk_weights.valid_records.pluck(:fish_ids).flatten & ids"));
assert.ok(ctrl.includes("t.weighings.valid_records.sum(:weight_grams) + t.bulk_weights.valid_records.sum(:residual_grams)"));
assert.ok(ctrl.includes("group.update!(residual_grams: bulk_residual!(group.weight_grams, weights))"));
assert.ok(ctrl.includes('pool = pool.select { |r| r.weight_grams.present? } if %w[biggest smallest total nearest].include?(kind)'));
assert.ok(ctrl.includes('kind == "total" && (category["min_weight_grams"] || t.min_weight_grams).zero?'));
assert.ok(ctrl.includes("most_qualification_note(t, r, primary)")&&ctrl.includes("most_qualification_note(t, r, category)"));
assert.ok(bulk.includes("total - individual_weights.compact.sum")&&bulk.includes("missing.zero? && residual != 0"));
assert.ok(ctrl.includes("def most_criteria\n      with_visible_tournament_lock do\n        require_owner"));
assert.ok(vis.includes('data.delete(:bulk_weights) unless f["total_weight"] && f["history"] && f["seats"] && f["fish_count"] && f["schedule"]'));
console.log("PASS 023: bulk selection, subtraction, input guard, seat switch, defaults, legacy criteria and server/aggregate/privacy contracts.");
