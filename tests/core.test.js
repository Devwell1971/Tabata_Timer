import test from "node:test";
import assert from "node:assert/strict";
import {normalizeWorkout,compileWorkout,segmentAt,formatClock,formatTime,computeStats} from "../core.js";

test("classic Tabata is exactly four minutes, including final rest",()=>{
 const p=compileWorkout({type:"tabata",work:20,rest:10,rounds:8});
 assert.equal(p.total,240);
 assert.equal(p.segments.length,16);
 assert.equal(segmentAt(p.segments,0),0);
 assert.equal(segmentAt(p.segments,19.99),0);
 assert.equal(segmentAt(p.segments,20),1);
 assert.equal(segmentAt(p.segments,30),2);
 assert.equal(segmentAt(p.segments,230),15);
 assert.equal(segmentAt(p.segments,240),16);
});
test("set breaks are inserted only between sets",()=>{
 const p=compileWorkout({work:40,rest:20,rounds:2,sets:2,setRest:45,warmup:120,cooldown:60});
 assert.equal(p.total,425);
 assert.equal(p.segments.filter(x=>x.kind==="setrest").length,1);
 assert.equal(p.segments.filter(x=>x.kind==="rest").length,2);
 assert.equal(p.segments[0].kind,"warmup");
 assert.equal(p.segments[p.segments.length-1].kind,"cooldown");
});
test("no rest creates adjacent work segments",()=>{
 const p=compileWorkout({work:30,rest:0,rounds:4});
 assert.equal(p.total,120);
 assert.equal(p.segments.length,4);
 assert.equal(p.segments[1].start,30);
});
test("invalid values are clamped safely",()=>{
 const w=normalizeWorkout({name:"",work:-50,rest:-3,rounds:800,sets:100,exercises:["Move",13]});
 assert.equal(w.work,1);assert.equal(w.rest,0);assert.equal(w.rounds,99);assert.equal(w.sets,20);assert.equal(w.name,"My workout");
 assert.deepEqual(w.exercises,["Move"]);
});
test("formatting and statistics",()=>{
 assert.equal(formatClock(62),"01:02");
 assert.equal(formatClock(3),"00:03");
 assert.equal(formatTime(120),"2m 00s");
 const now=new Date(2026,11,30);
 const logs=[{duration:120,endedAt:new Date(2026,11,30).toISOString(),completed:true}];
 const s=computeStats(logs,now);
 assert.equal(s.sessions,1);assert.equal(s.streak,1);assert.equal(s.totalSec,120);
});

test("ordinary HIIT skips final rest; Tabata can opt out",()=>{
 const hiit=compileWorkout({type:"hiit",work:20,rest:10,rounds:8});
 const short=compileWorkout({type:"tabata",work:20,rest:10,rounds:8,finalRest:false});
 assert.equal(hiit.total,230);assert.equal(short.total,230);
});
