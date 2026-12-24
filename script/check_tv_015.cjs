// TV-only change smoke checks; not an Ember or real TV render.
const fs=require("node:fs"), path=require("node:path"), assert=require("node:assert/strict");
const root=path.resolve(__dirname,"..");
const src=fs.readFileSync(path.join(root,"assets/javascripts/discourse/components/sorae-live-board.gjs"),"utf8");
const body=src.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
const Board=new Function("Component",body+";return LiveBoard;")(class {});
const test=Object.create(Board.prototype);
function set(name,value){Object.defineProperty(test,name,{value,configurable:true});}
set("awards",[{result:{weighed_at:"2026-12-22T04:09:00Z"}},{}]);
assert.equal(test.tvAwardDensity,"large");
assert.equal(test.tvAwards[0].weighClock,"11:09");
set("awards",Array(6).fill({}));
assert.equal(test.tvAwardDensity,"compact");assert.equal(test.tvAwards.length,4);
set("showMost",false);set("ranking",[{rank:1}]);set("countRanking",[]);
assert.equal(test.tvRankDensity,"single");
set("ranking",Array(3).fill({}));assert.equal(test.tvRankDensity,"normal");
set("showMost",true);set("countRanking",Array(3).fill({}));assert.equal(test.tvRankDensity,"compact");
set("history",[{id:1}]);assert.equal(test.tvRecentDensity,"single");
set("history",Array(6).fill({}));assert.equal(test.tvRecentDensity,"normal");assert.equal(test.tvRecent.length,4);
set("timer","09:19:41");assert.equal(test.tvClockDensity,"large");
set("timer","2 ngày 09:19:41");assert.equal(test.tvClockDensity,"compact");
const tv=src.slice(src.indexOf('<div class="sl-tv-stage">'),src.indexOf('<div class="sl-scoreboard-hero">'));
assert.ok(tv.includes("sl-tv-award-seat")&&tv.includes("sl-tv-award-value"));
assert.ok(tv.includes("this.display.fish_count")&&tv.includes("this.showAwards")&&tv.includes("this.showRanking")&&tv.includes("this.showHistory"));
assert.ok(!tv.includes("Chưa đặt")&&!tv.includes("sl-tv-seat-grid"));
assert.ok(tv.includes('data-latest={{if r.latest "yes" "no"}}'));
console.log("PASS TV display density, weigh time, ranking/recent caps, long countdown, privacy guards, no seat map, new fish highlight marker.");
