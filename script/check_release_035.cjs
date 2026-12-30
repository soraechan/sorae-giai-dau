const assert=require("node:assert/strict"),fs=require("node:fs");
const root=__dirname+"/../";
const src=fs.readFileSync(root+"assets/javascripts/discourse/components/sorae-live-board.gjs","utf8");
const code=src.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
let requests=[],resolvePhoto;
const {Live,prizeText}=new Function("Component","ajax","compressPhoto","clearDraft","document","FormData",code+";return {Live:LiveBoard,prizeText};")(class {},async(url,options)=>requests.push({url,...options}),()=>new Promise(resolve=>resolvePhoto=resolve),()=>{}, {getElementById:()=>null},class{*[Symbol.iterator](){yield ["reason","Cập nhật ảnh"];yield ["seat","1"];}});
const b=Object.create(Live.prototype);
const seats=[
 {number:1,count:3,eligible_fish_count:2,count_rank:2,biggest_rank:3,biggest_rank_grams:8000,smallest_rank:1,smallest_rank_grams:1780,occupied:true},
 {number:2,count:4,eligible_fish_count:4,count_rank:1,biggest_rank:1,biggest_rank_grams:12000,smallest_rank:4,smallest_rank_grams:12000,occupied:true},
 {number:3,count:1,eligible_fish_count:1,count_rank:3,biggest_rank:2,biggest_rank_grams:9220,smallest_rank:3,smallest_rank_grams:9220,occupied:true},
 {number:4,count:1,eligible_fish_count:1,count_rank:4,biggest_rank:4,biggest_rank_grams:7800,smallest_rank:2,smallest_rank_grams:7800,occupied:true},
 {number:5,count:1,eligible_fish_count:0,biggest_rank:null,biggest_rank_grams:null,smallest_rank:null,smallest_rank_grams:null,seat_max_weight_grams:50000,seat_min_weight_grams:50000},
 {number:6,count:0}];
for(const [key,value] of Object.entries({seats,showManage:true,showMost:true,showAwards:true,isFinished:false,display:{booked:true,fish_count:true,ranking:true},data:{id:3,competition:true,awards:[{key:"a",title:"Giải lớn nhất",result:{seat:2}}]},seatMode:"max",busy:false,correctionPhotoSequence:0,correctionPhoto:"",correctionPhotoBusy:false,correctionPhotoError:""}))Object.defineProperty(b,key,{value,writable:true,configurable:true});
assert.deepEqual(b.seatResults.map(s=>s.number),[2,3,1,4]);
assert.equal(b.seatResults[0].rankBadge,"🥇 1");
assert.equal(b.seatResults[3].rankBadge,"#4");
assert.equal(b.visibleSeats[4].metric,"");
assert.equal(b.visibleSeats[1].hasAward,true);
assert.equal(b.visibleSeats[0].hasAward,false);
b.seatMode="min";
assert.deepEqual(b.seatResults.map(s=>s.number),[1,4,3,2]);
assert.equal(b.seatResults[0].metric,"1,78 kg");
assert.equal(b.seatResults[0].rankBadge,"🥇 1");
b.seatMode="most";assert.deepEqual(b.seatResults.map(s=>s.number),[2,1,3,4]);assert.equal(b.visibleSeats[4].metric,"0 tính giải");
b.seatMode="fish";assert.equal(b.visibleSeats[4].rank,5);
assert.deepEqual(b.visibleSeats.map(s=>s.number),[1,2,3,4,5,6]);
b.display.ranking=false;assert.ok(b.visibleSeats.every(s=>!s.rankBadge));
assert.equal(prizeText("5000000"),"5.000.000 đ");
assert.equal(prizeText("1 cần câu + 500.000 đ"),"1 cần câu + 500.000 đ");
const ctl=fs.readFileSync(root+"app/controllers/sorae_tournaments/tournaments_controller.rb","utf8");
const correction=ctl.split("def correct_weighing")[1].split("\n    def ")[0];
assert.match(correction,/params\[:photo_data\].present\? \? receive_photo\(params\[:photo_data\]\) : r.photo_upload/);
assert.match(correction,/r.update!\(/);assert.doesNotMatch(correction,/weighings.create!/);
assert.match(src,/capture="environment"/);assert.match(src,/sl-no-photo[^>]*>🐟/);
const audit=fs.readFileSync(root+"app/models/sorae_tournaments/audit_presentation.rb","utf8");
assert.match(audit,/award_diff/);assert.match(audit,/return unless label/);assert.doesNotMatch(audit,/\.to_json/);
(async()=>{
  b.perform=async fn=>fn();
  const event={preventDefault(){},currentTarget:{}};
  b.correction={id:21};await b.saveCorrection(event);
  await new Promise(r=>setImmediate(r));assert.equal(requests[0].url,"/giai-dau/3/weighings/21.json");assert.ok(!("photo_data" in requests[0].data));
  b.correction={id:21};const photo=b.chooseCorrectionPhoto({target:{files:[{}]}});
  assert.equal(b.correctionBusy,true);b.saveCorrection(event);assert.equal(requests.length,1);
  resolvePhoto({data:"data:image/jpeg;base64,TEST"});await photo;
  b.saveCorrection(event);await new Promise(r=>setImmediate(r));assert.equal(requests[1].data.photo_data,"data:image/jpeg;base64,TEST");assert.equal(b.correction,null);
  b.correction={id:21};const cancelled=b.chooseCorrectionPhoto({target:{files:[{}]}});b.closeCorrection();resolvePhoto({data:"late"});await cancelled;assert.equal(b.correctionPhoto,"");
  console.log("PASS 035: independent ranks, eligible weights, all seats, award vs rank, privacy, prize labels, photo preservation and async correction.");
})().catch(e=>{console.error(e);process.exitCode=1;});
