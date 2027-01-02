const assert=require("node:assert/strict"),fs=require("node:fs");
const src=fs.readFileSync(__dirname+"/../assets/javascripts/discourse/components/sorae-live-board.gjs","utf8");
const getter=n=>src.split("\n").find(s=>s.startsWith("  get "+n+"("));
const C=new Function("return class{"+["tvAwardDensity","tvRecent","tvRanking","tvCountRanking","tvCategoryRankings","continuous","publicTabs"].map(getter).join("\n")+"}")();
const c=new C();for(const [n,expect] of [[1,"1"],[2,"2"],[3,"3"],[4,"4"],[6,"3"],[8,"4"]]){c.tvAwards=Array(n);assert.equal(c.tvAwardDensity,expect)}
c.history=Array(10);c.ranking=Array(8);c.countRanking=Array(9);c.categoryRankings=[{rows:Array(6)},{rows:Array(6)},{rows:Array(6)}];assert.equal(c.tvRecent.length,6);assert.equal(c.tvRanking.length,3);assert.equal(c.tvCountRanking.length,3);assert.equal(c.tvCategoryRankings.length,3);assert.equal(c.tvCategoryRankings[2].rows.length,3);
c.args={};c.showManage=false;c.ownerTabDefs=[{key:"operations"},{key:"seats"},{key:"awards"},{key:"gifts"},{key:"ranking"},{key:"history"},{key:"info"}];assert(c.continuous);assert.deepEqual(c.publicTabs.map(x=>x.key),["awards","seats","ranking","history","gifts","info"]);c.showManage=true;c.managerUnified=false;assert(!c.continuous);c.managerUnified=true;assert(c.continuous);
const css=fs.readFileSync(__dirname+"/../assets/stylesheets/sorae-giai-dau.scss","utf8");assert(css.includes(':not([data-continuous=true])[data-owner-panel'));assert(css.includes(':not(.sorae-live-tv):not([data-continuous=true])'));assert(src.includes("{{continuousNav}}"));
console.log("PASS 054: TV grid counts, compact ranking, recent feed, continuous public & managed views.");
