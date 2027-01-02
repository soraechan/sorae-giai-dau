const assert=require("node:assert/strict"),fs=require("node:fs");
const s=fs.readFileSync(__dirname+"/../assets/javascripts/discourse/components/sorae-live-board.gjs","utf8");
const getter=n=>s.split("\n").find(x=>x.startsWith("  get "+n+"("));
const C=new Function("return class{"+["confirmationRequired","reportSaveLabel","lateWeigh"].map(getter).join("\n")+"}")();
const c=new C();c.data={catch_cutoff_iso:"2027-01-02T11:00:00+07:00"};c.offset=0;c.now=Date.parse("2027-01-02T10:00:00+07:00");assert(!c.confirmationRequired);c.now=Date.parse("2027-01-02T11:00:01+07:00");assert(c.confirmationRequired);assert(c.reportSaveLabel.includes("không tính"));c.lateConfirmed=true;assert(c.reportSaveLabel.includes("tính giải"));assert(!s.includes('<select name="weight_unit"'));assert(s.includes('fields.late_confirm=String(this.lateConfirmed)'));
const rb=fs.readFileSync(__dirname+"/../app/controllers/sorae_tournaments/tournaments_controller.rb","utf8");assert(rb.includes('outside = late_phase && !confirmed'));assert(rb.includes('review_status = "invalid"'));assert(rb.includes('confirmed_from = [confirmed_from, link.visit.started_at].max'));assert(rb.includes('%w[running settling].include?(@tournament.status)'));
const gift=fs.readFileSync(__dirname+"/../app/models/sorae_tournaments/gift_allocation.rb","utf8");assert(gift.includes('Không xác nhận cá lên hợp lệ trong giờ thi đấu'));
console.log("PASS 055: late state & unconfirmed label, kg-only UI, server review, linked visit window and gift exclusion (offline).");
