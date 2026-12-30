const assert=require("node:assert/strict"),fs=require("node:fs");
const root=__dirname+"/../";
const src=fs.readFileSync(root+"assets/javascripts/discourse/components/sorae-live-board.gjs","utf8");
const code=src.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
const Live=new Function("Component","getOwner",code+";return LiveBoard;")(class {},()=>({factoryFor:()=>undefined}));
const b=Object.create(Live.prototype);
const seats=[
 {number:1,occupied:true,count:3,eligible_fish_count:3,seat_max_weight_grams:3000,seat_min_weight_grams:500,biggest_rank:2,biggest_rank_grams:3000,smallest_rank:1,smallest_rank_grams:500,seat_max_label:"3 kg",seat_min_label:"0,5 kg",fish_summary:[{species:"Chép",count:3,grams:4200,unweighed:0}],public_angler:"Anh A"},
 {number:2,occupied:true,count:2,eligible_fish_count:1,seat_max_weight_grams:4500,seat_min_weight_grams:1000,biggest_rank:1,biggest_rank_grams:4500,smallest_rank:2,smallest_rank_grams:1000,seat_max_label:"4,5 kg",seat_min_label:"1 kg",fish_summary:[{species:"Trắm",count:2,grams:5500,unweighed:0}]},
 {number:3,count:0}
];
for(const [key,value] of Object.entries({seats,showManage:true,showMost:true,showAwards:true,isFinished:false,display:{booked:true,fish_count:true,ranking:true},data:{competition:true,awards:[{key:"largest",title:"Giải Nhất",result:{seat:2}},{key:"second",title:"Giải Nhì",result:{seat:1},confirmed:true}]},seatMode:"max"})) Object.defineProperty(b,key,{value,writable:true,configurable:true});
assert.deepEqual(b.seatResults.map(s=>s.number),[2,1]);
assert.equal(b.seatResults[0].awardLabels[0].title,"Giải Nhất");
assert.equal(b.seatResults[1].fishSummary[0].label,"3 con · 4,2 kg");
b.seatMode="min";assert.deepEqual(b.seatResults.map(s=>s.number),[1,2]);
b.seatMode="award";assert.equal(b.seatResults.length,2);
assert.deepEqual(b.visibleSeats.map(s=>s.number),[1,2,3]);assert.ok(!src.includes('placeholder="Tìm số ô"'));
b.showAwards=false;assert.equal(b.seatResults.length,0);
assert.match(src,/@competitionInfo=\{\{this.selectedSeatCompetition\}\}/);
assert.match(fs.readFileSync(root+"app/models/sorae_tournaments/visibility.rb","utf8"),/s.delete\(:fish_summary\) unless f\["history"\] && f\["fish_count"\]/);
console.log("PASS 031: sort/all seats, weights by species, actual award recipients, visibility and shared seat binding.");
