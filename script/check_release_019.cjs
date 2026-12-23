// Regression/view-model tests; not a Glimmer or Rails runtime test.
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const root=path.resolve(__dirname,".."),dir=path.join(root,"assets/javascripts/discourse/components");
const source=name=>fs.readFileSync(path.join(dir,name),"utf8");
function load(file,name,extra={}){
  const code=source(file).replace(/^import .*$/gm,"").replace(/<template>[\s\S]*?<\/template>/g,"").replace(/@(tracked|action)\s+/g,"").replace("export default class","class").replace("export function","function");
  const Component=class{constructor(args){this.args=args;}willDestroy(){}};
  return new Function("Component",...Object.keys(extra),code+";return "+name+";")(Component,...Object.values(extra));
}
const Live=load("sorae-live-board.gjs","LiveBoard");
const now=Date.parse("2026-12-23T02:37:00Z");
const b=Object.create(Live.prototype);
Object.assign(b,{args:{},now,offset:0,data:{display:{sessions:true},seat_warning_minutes:30,ends_at_iso:"2026-12-23T14:00:00Z",recording_mode:"flexible",award_categories:[],gifts:[]},weighWhen:"",weighTime:false,catchGift:"",lateConfirmed:false});
function session(minutes){return b.sessionInfo({occupied:true,session_ends_iso:new Date(now+minutes*60000).toISOString()});}
for(const [minutes,label,state] of [[-417,"Quá giờ 6 giờ 57 phút","expired"],[-1501,"Quá giờ 1 ngày 1 giờ 1 phút","expired"],[0,"Vừa hết ca","expired"],[5,"Còn 5 phút","urgent"],[30,"Còn 30 phút","soon"],[60,"Còn 1 giờ","normal"],[63,"Còn 1 giờ 3 phút","normal"],[1440,"Còn 1 ngày","normal"]]){
  assert.equal(session(minutes).session_label,label);assert.equal(session(minutes).session_state,state);
}
assert.equal(b.sessionInfo({occupied:true}).session_label,"Chưa có giờ hết ca");
b.weighWhen="2026-12-23T21:30";assert.equal(b.lateWeigh,true);assert.equal(b.showWeighTime,false);assert.equal(b.exactCatchRequired,false);
b.data.award_categories=[{kind:"last"}];assert.equal(b.exactCatchRequired,true);
b.confirmLate({target:{checked:true}});assert.equal(b.weighTime,true);
b.data.award_categories=[];b.catchGift="2";b.confirmLate({target:{checked:false}});assert.equal(b.catchGift,"");
b.weighWhen="";b.weighQuantity="3";assert.equal(b.showWeighWeight,false);b.weighQuantity="1";assert.equal(b.showWeighWeight,true);
b.setWeighField("weighNote",{target:{value:"Cá lên trước giờ hết chương trình"}});b.now+=60000;assert.equal(b.weighNote,"Cá lên trước giờ hết chương trình");
b.weighSuccess={seat:6,previousGifts:JSON.stringify([{grants:[{id:1,seat:6}]}])};
b.data.gifts=[{id:2,title:"Tặng gà",reward:"1 gà",grants:[{id:1,seat:6,approved:true},{id:2,seat:6,approved:true},{id:3,seat:6,approved:false},{id:4,seat:7,approved:true}]}];
assert.deepEqual(b.newGiftSummary,[{id:2,title:"Tặng gà",reward:"1 gà",count:2,pending:1}]);
const Form=load("sorae-giai-dau-form.gjs","TournamentForm");
const f=new Form({});assert.equal(f.recordingMode,"flexible");assert.equal(f.rulesMarkdownFlag,"true");assert.equal(f.prizesMarkdownFlag,"true");
f.setOneAward({target:{value:"false"}});assert.equal(f.multipleAwards,true);
const legacy=new Form({item:{recording_mode:"weight",rules:"Nội quy",prizes:"Giải cũ",rules_blocks:[{type:"text",text:"Nội quy",bold:true},{type:"image",url:"https://example.test/original/1X/a.jpg"}]}});
assert.equal(legacy.recordingMode,"weight");assert.equal(legacy.keepLegacy,true);assert.equal(legacy.rulesValue,"Nội quy");assert.equal(legacy.rulesMarkdownFlag,"false");assert.ok(legacy.markdown.includes("![Ảnh điều lệ]"));
legacy.changeMarkdown(legacy.markdown+"\nThêm");assert.equal(legacy.keepLegacy,false);assert.equal(legacy.rulesMarkdownFlag,"true");
legacy.changePrizes("**Quà mới**");assert.equal(legacy.prizesMarkdownFlag,"true");
legacy.restoreDraft({detail:{rules:"Nội quy",rules_markdown:"false",prizes:"Giải cũ",prizes_markdown:"false"}});assert.equal(legacy.keepLegacy,true);assert.ok(legacy.markdown.includes("![Ảnh điều lệ]"));
const Editor=load("sorae-award-editor.gjs","SoraeAwardEditor");
const a=new Editor({});assert.equal(a.rows.length,2);a.add("most");assert.equal(a.rows.length,3);assert.equal(a.rows[2].open,true);
a.move("most",-1);assert.deepEqual(a.rows.map(r=>r.kind),["biggest","most","smallest"]);assert.deepEqual(JSON.parse(a.payload).map(r=>r.priority),[1,3,2]);
const normalize=load("sorae-native-editor.gjs","editorText");
assert.equal(normalize("**Nội dung**"),"**Nội dung**");assert.equal(normalize({value:"Văn bản"}),"Văn bản");assert.equal(normalize({target:{value:"Văn bản"}}),"Văn bản");assert.equal(normalize({unexpected:123}),null);
const ctrl=fs.readFileSync(path.join(root,"app/controllers/sorae_tournaments/tournaments_controller.rb"),"utf8"),gift=fs.readFileSync(path.join(root,"app/models/sorae_tournaments/gift_allocation.rb"),"utf8"),visibility=fs.readFileSync(path.join(root,"app/models/sorae_tournaments/visibility.rb"),"utf8"),css=fs.readFileSync(path.join(root,"assets/stylesheets/sorae-giai-dau.scss"),"utf8");
assert.ok(ctrl.includes('catch_confirmed_from: confirmed_from')&&ctrl.includes('caught_at = nil')&&ctrl.includes('t.gift_programs')&&ctrl.includes('GiftAllocation.refresh!(@tournament)'));
assert.ok(gift.includes('r.within_catch_window?')&&gift.includes('own.include?(r.id)')&&gift.includes('remaining = p.stock ?'));
assert.ok(ctrl.includes('raise Discourse::InvalidAccess unless can_create?')&&ctrl.includes('def editor_image'));
assert.ok(visibility.includes(':prizes_html')&&visibility.includes('data.delete(field)'));
assert.ok(css.includes('.sl-weigh-modal')&&css.includes('.sl-weight-form .sl-submit { position: static')&&css.includes('repeat(4,minmax(0,1fr))'));
assert.ok(!source("sorae-giai-dau-form.gjs").includes("Dùng trình soạn ảnh và màu chữ"));
assert.ok(source("sorae-native-editor.gjs").includes('uploadWeighing("/giai-dau/editor-image.json"'));
console.log("PASS 019: ca labels/states, late confirmation, exact-time awards, note isolation, batch weight, gift success, create/edit defaults, legacy rules, prize markdown, award priority, editor callback, upload and privacy source guards.");
