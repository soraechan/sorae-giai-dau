// Unit/view-model regression for input isolation. No real Glimmer/browser runtime.
const assert=require("node:assert/strict"),fs=require("node:fs"),path=require("node:path");
const root=path.resolve(__dirname,".."),dir=path.join(root,"assets/javascripts/discourse/components");
const texts={};
function load(file,name){
 const source=texts[file]=fs.readFileSync(path.join(dir,file),"utf8");
 const code=source.replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class");
 const Component=class{constructor(args){this.args=args;}willDestroy(){}};
 return new Function("Component",code+";return "+name+";")(Component);
}
const Live=load("sorae-live-board.gjs","LiveBoard");
const Gift=load("sorae-spontaneous-gifts.gjs","SpontaneousGifts");
const Gifts=load("sorae-gifts.gjs","Gifts");
const input=(value,type="text",checked=false)=>({target:{value,type,checked}});
const now=Date.parse("2026-12-22T03:00:00Z");
const data={id:1,server_now:new Date(now).toISOString(),can_manage:true,status:"running",recording_mode:"flexible",ends_at_iso:"2026-12-22T11:00:00Z",display:{booked:true,sessions:true,fish_count:true},seats:[{number:7,reserved:true,reservation_name:"Anh Nam",reservation_note:"Khách quen",reservation_at:"2026-12-22T10:00"},{number:8,occupied:true,angler_label:"Anh Hải",session_starts_at:"2026-12-22T09:00",session_ends_at:"2026-12-22T14:00",session_ends_iso:"2026-12-22T07:00:00Z"},{number:9}],awards:[{key:"custom",manual:true,result:{seat:8,recipient:"Tên cũ",note:"Ghi chú cũ"}}]};
const oldInterval=global.setInterval;
global.setInterval=()=>0;
let board;
try {board=new Live({item:data,tv:false});} finally {global.setInterval=oldInterval;}
board.now=now;board.offset=0;board.activeSeat=7;
board.toggleReceive();assert.equal(board.receiveName,"Anh Nam");
// Simulate each keystroke/input event and 1-second reactive tick, including Vietnamese.
for(const value of ["","N","Ng","Nguyễn","Nguyễn Văn","Nguyễn Văn Đức"]){
 board.setSeatField("receiveName",input(value));board.now+=1000;
 // Consume the live seat getter as the template would and verify the field stays independent.
 void board.currentSeat;assert.equal(board.receiveName,value);
}
for(let i=0;i<70;i++){board.now+=1000;void board.currentSeat;assert.equal(board.receiveName,"Nguyễn Văn Đức");}
board.data={...data,seats:data.seats.map(s=>s.number===7?{...s,reservation_name:"Tên mới từ máy chủ"}:s)};
assert.equal(board.receiveName,"Nguyễn Văn Đức");
// User explicitly clears input; fallback must not reinsert original name.
board.setSeatField("receiveName",input(""));board.now+=1000;assert.equal(board.receiveName,"");
board.toggleReceive();assert.equal(board.receiveName,"Tên mới từ máy chủ");
board.setSeatField("receiveName",input("Anh Đạt"));
board.setSessionStart(input("2026-12-22T10:30"));board.quickHours(6);
board.setDurationInput(input(""));board.now+=1000;assert.equal(board.durationInput,"");
board.setDurationInput(input("5.25"));board.customHours(input("5.25"));assert.equal(board.sessionEnd,"2026-12-22T15:45");
board.setSessionEnd(input("2026-12-22T16:00"));board.now+=1000;assert.equal(board.sessionEnd,"2026-12-22T16:00");assert.equal(board.receiveName,"Anh Đạt");
board.toggleReservation();assert.equal(board.seatDraft.reservationName,"Tên mới từ máy chủ");
board.setSeatField("reservationName",input("Chị Hương"));board.setSeatField("reservationNote",input("Đến muộn 15 phút"));board.changeReservation(input("2026-12-23T09:30"));board.now+=1000;void board.currentSeat;
assert.equal(board.seatDraft.reservationName,"Chị Hương");assert.equal(board.seatDraft.reservationNote,"Đến muộn 15 phút");assert.equal(board.reservationDate,"2026-12-23T09:30");
board.activeSeat=8;board.openSession("edit_session");assert.equal(board.seatDraft.sessionName,"Anh Hải");board.setSeatField("sessionName",input("Hải sửa"));board.now+=1000;assert.equal(board.seatDraft.sessionName,"Hải sửa");assert.deepEqual(board.vacantSeats.map(s=>s.number),[9]);
board.openManualAward("custom");assert.deepEqual(board.awardDraft,{seat:"8",recipient:"Tên cũ",note:"Ghi chú cũ"});board.setAwardField("recipient",input("Anh Thắng"));board.setAwardField("note",input("Giải phụ"));board.now+=1000;void board.awards;assert.equal(board.awardDraft.recipient,"Anh Thắng");assert.equal(board.awardDraft.note,"Giải phụ");
board.openCorrection({id:3,weight_grams:1234,species:"Chép",seat:8});board.setCorrectionField("species",input("Trắm"));board.now+=1000;assert.equal(board.correction.species,"Trắm");assert.equal(board.correction.id,3);
board.setQuantity(input(""));assert.equal(board.weighQuantity,"");board.setQuantity(input("2"));assert.equal(board.showWeighWeight,false);board.setQuantity(input("1"));assert.equal(board.showWeighWeight,true);
board.restoreWeighDraft({detail:{fish_quantity:"3",species:"Cá rô phi",weight_unit:"g",request_key:"12345678-1234-1234-1234-123456789abc"}});assert.equal(board.weighSpecies,"Cá rô phi");assert.equal(board.weighQuantity,"3");assert.equal(board.weighUnit,"g");
const gift=new Gift({manage:true,seat:{number:7},data:{status:"running",spontaneous_gifts:[]}});gift.add();gift.pickKind("cash");gift.setField("title",input("Rung chiều"));gift.setField("value",input("200.000 đ"));gift.setField("public_value",input("true","checkbox",false));gift.pickKind("pending");gift.pickKind("cash");assert.equal(gift.fields.title,"Rung chiều");assert.equal(gift.fields.value,"200.000 đ");assert.equal(gift.fields.public_value,false);
gift.edit({id:12,kind:"cash",delivered:true,title:"Đã trao",public_value:true});gift.restoreGift({detail:{form_kind:"pending",delivered:false}});assert.equal(gift.formKind,"cash");assert.equal(gift.fields.delivered,true);
const giftBoard=new Gifts({data:{starts_at:"2026-12-22T06:00",ends_at:"2026-12-22T12:00",recurrence_days:[6],recurrence_auto:true,gifts:[{id:1,stock:25}]}});
giftBoard.toggle();giftBoard.setDate("start",input("2026-12-22T09:00"));giftBoard.setRecurrence("days",input("0,6"));giftBoard.setRecurrence("auto",input("true","checkbox",false));giftBoard.setStock(1,input("30"));
giftBoard.args={data:{starts_at:"2026-12-22T07:00",recurrence_days:[1],recurrence_auto:true,gifts:[{id:1,stock:26}]}};
assert.equal(giftBoard.dates.start,"2026-12-22T09:00");assert.equal(giftBoard.days,"0,6");assert.equal(giftBoard.auto,false);assert.equal(giftBoard.gifts[0].inputStock,"30");
const live=texts["sorae-live-board.gjs"];
assert.ok(live.includes('value={{this.receiveName}} {{on "input" (fn this.setSeatField "receiveName")}}'));
assert.ok(!live.includes('value={{this.currentSeat.reservation_name}}')&&!live.includes('value={{this.currentSeat.angler_label}}'));
assert.ok(live.includes('value={{this.weighSpecies}} {{on "input" this.setSpecies}}'));
assert.ok(live.includes('this.tv?20000:60000')&&live.includes('}, 1000)'));
assert.ok(live.includes('this.args.paused')&&live.includes('this.hasOpenEditor'));
console.log("PASS hotfix 018.1: Vietnamese text, 70 tick regression, clearing, snapshot reload, date/duration, reservation, correction, award, quantity, gift kind and stock.");

const draftSource=fs.readFileSync(path.join(root,"assets/javascripts/discourse/lib/sorae-drafts.js"),"utf8");
assert.ok(draftSource.includes('form.addEventListener("compositionstart",compositionStart)'));
assert.ok(draftSource.includes('form.removeEventListener("compositionstart",compositionStart)'));
console.log("PASS IME guard source and cleanup.");
