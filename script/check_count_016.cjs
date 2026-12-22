// JS logic and source smoke checks, not Rails/Ember integration.
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const root=path.resolve(__dirname,".."), components=path.join(root,"assets/javascripts/discourse/components");
function load(file,name){const source=fs.readFileSync(path.join(components,file),"utf8");const code=source.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");return [new Function("Component",code+";return "+name+";")(class {}),source];}
const [Board,source]=load("sorae-live-board.gjs","LiveBoard");
const board=Object.create(Board.prototype);
board.data={recording_mode:"count",display:{ranking:true,total_weight:true},competition:true,show_most:true};
assert.equal(board.canBatch,true);assert.equal(board.weightRequired,false);assert.equal(board.showWeightRanking,false);assert.equal(board.showTotalWeight,false);
board.data.recording_mode="flexible";assert.equal(board.canBatch,true);assert.equal(board.showWeightRanking,true);
board.data.recording_mode="weight";assert.equal(board.weightRequired,true);assert.equal(board.canBatch,false);
board.now=0;board.offset=0;assert.equal(board.decorate({weight_grams:null}).weight_label,"1 con · Chưa cân");
assert.equal(board.decorate({weight_grams:7090}).has_weight,true);
assert.ok(source.includes('name="fish_quantity"')&&source.includes('fish:s.count?s.count+" cá"') && source.includes('{{s.metric}}'));
const [Editor]=load("sorae-award-editor.gjs","SoraeAwardEditor");
const editor=Object.create(Editor.prototype);
editor.items=[{key:"most",kind:"most",min_kg:"0",priority:"1",tie_break:"latest"},{key:"big",kind:"biggest",min_kg:"1.5"}];
const [a,b]=JSON.parse(editor.payload);
assert.equal(a.min_weight_grams,0);assert.equal(a.priority,1);assert.equal(a.tie_break,"latest");assert.equal(b.min_weight_grams,1500);assert.equal(b.priority,null);
const c=fs.readFileSync(path.join(root,"app/controllers/sorae_tournaments/tournaments_controller.rb"),"utf8");
assert.ok(c.includes("quantity.times do |index|")&&c.includes("index.zero? ? key : nil")&&c.includes("eligible.where.not(weight_grams: nil)"));
assert.ok(c.includes("session_fish_count: manage &&")&&c.includes("t.recording_mode"));
console.log("PASS count/flexible/legacy UI modes, null label, award editor serialization, batch and privacy source guards.");
