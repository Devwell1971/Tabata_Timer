// Pure timer and workout functions. No UI, storage, or browser dependencies.
export const BUILT_INS = [
  {id:"tabata-classic", name:"Tabata Classic", type:"tabata", category:"HIIT", work:20, rest:10, rounds:8, sets:1, setRest:0, warmup:0, cooldown:0, exercises:[], favorite:true},
  {id:"hiit-burner", name:"HIIT Burner", type:"hiit", category:"HIIT", work:40, rest:20, rounds:12, sets:1, setRest:0, warmup:120, cooldown:120, exercises:[], favorite:true},
  {id:"full-body-circuit", name:"Full Body Circuit", type:"circuit", category:"Strength", work:40, rest:20, rounds:8, sets:2, setRest:60, warmup:120, cooldown:120, exercises:["Squats","Push-ups","Lunges","Mountain climbers"]},
  {id:"emom-strength", name:"EMOM Strength", type:"emom", category:"Strength", work:45, rest:15, rounds:10, sets:1, setRest:0, warmup:0, cooldown:0, exercises:["Squats","Press","Rows"]},
  {id:"cardio-boost", name:"Cardio Boost", type:"hiit", category:"Cardio", work:45, rest:15, rounds:8, sets:1, setRest:0, warmup:60, cooldown:60, exercises:[]},
  {id:"run-walk", name:"Run / Walk", type:"runwalk", category:"Cardio", work:120, rest:60, rounds:8, sets:1, setRest:0, warmup:180, cooldown:180, exercises:["Run","Walk"]},
  {id:"amrap-12", name:"12-Minute AMRAP", type:"amrap", category:"Strength", work:720, rest:0, rounds:1, sets:1, setRest:0, warmup:0, cooldown:0, exercises:["Squats","Push-ups","Sit-ups"]}
];
export const DEFAULT_SETTINGS={theme:"light",sound:true,soundTheme:"camp",volume:65,voice:false,haptics:true,keepAwake:true,largeType:false,countdown:true};
export const n=(value,min,max,fallback)=>{const raw=String(value??"").trim();if(!raw)return fallback;const x=Number(raw);return Number.isFinite(x)?Math.max(min,Math.min(max,Math.round(x))):fallback};
export function normalizeWorkout(x={}){
  const work=n(x.work,1,3600,20),rest=n(x.rest,0,3600,10);
  return {
    id:typeof x.id==="string"&&x.id.length<100?x.id:"custom",
    name:typeof x.name==="string"&&x.name.trim()?x.name.trim().slice(0,65):"My workout",
    type:typeof x.type==="string"&&x.type.length<32?x.type:"custom",
    category:typeof x.category==="string"&&x.category.length<32?x.category:"Custom",
    work,rest,rounds:n(x.rounds,1,99,8),sets:n(x.sets,1,20,1),
    setRest:n(x.setRest,0,3600,0),warmup:n(x.warmup,0,3600,0),
    finalRest:x.finalRest===undefined?x.type==="tabata":x.finalRest===true||x.finalRest==="on",
    cooldown:n(x.cooldown,0,3600,0),
    exercises:Array.isArray(x.exercises)?x.exercises.slice(0,50).filter(v=>typeof v==="string").map(v=>v.trim().slice(0,45)).filter(Boolean):[],
    favorite:!!x.favorite
  };
}
export function compileWorkout(raw){
  const w=normalizeWorkout(raw), segments=[];
  const add=(kind,seconds,label,set=0,round=0)=>{
    if(seconds<=0)return;
    const last=segments.length?segments[segments.length-1].end:0;
    segments.push({kind,seconds,label,set,round,start:last,end:last+seconds});
  };
  add("warmup",w.warmup,"Warm up");
  for(let set=1;set<=w.sets;set++){
    for(let round=1;round<=w.rounds;round++){
      const idx=((set-1)*w.rounds+round-1)%Math.max(w.exercises.length,1);
      const label=w.exercises[idx]|| (w.type==="runwalk"?"Run":"Work");
      add("work",w.work,label,set,round);
      if(round<w.rounds||w.finalRest)add("rest",w.rest,w.type==="runwalk"?"Walk":"Rest",set,round);
    }
    if(set<w.sets)add("setrest",w.setRest,"Set break",set,w.rounds);
  }
  add("cooldown",w.cooldown,"Cool down");
  const total=segments.length?segments[segments.length-1].end:0;
  return {workout:w,segments,total};
}
export function segmentAt(segments,elapsedSeconds){
  if(!segments.length)return -1;
  if(elapsedSeconds<0)return 0;
  let lo=0,hi=segments.length-1;
  while(lo<=hi){
    const mid=(lo+hi)>>1,seg=segments[mid];
    if(elapsedSeconds<seg.start)hi=mid-1;
    else if(elapsedSeconds>=seg.end)lo=mid+1;
    else return mid;
  }
  return elapsedSeconds>=segments[segments.length-1].end?segments.length:-1;
}
export function formatClock(sec){
  const t=Math.max(0,Math.ceil(Number.isFinite(sec)?sec:0));
  const min=Math.floor(t/60),s=t%60;
  return min>0?String(min).padStart(2,"0")+":"+String(s).padStart(2,"0"):"00:"+String(s).padStart(2,"0");
}
export function formatTime(sec){
  const s=Math.max(0,Math.round(Number.isFinite(sec)?sec:0));
  if(s>=3600)return Math.floor(s/3600)+"h "+Math.floor(s%3600/60)+"m";
  if(s>=60)return Math.floor(s/60)+"m "+String(s%60).padStart(2,"0")+"s";
  return s+"s";
}
export function basicProgress(elapsed,duration,countUp){
  return countUp?1:Math.max(0,Math.min(1,(duration-elapsed)/Math.max(1,duration)));
}
export function dayKey(date){
  const d=date instanceof Date?date:new Date(date);
  if(Number.isNaN(d.getTime()))return "";
  const y=d.getFullYear(),m=String(d.getMonth()+1).padStart(2,"0"),day=String(d.getDate()).padStart(2,"0");
  return y+"-"+m+"-"+day;
}
export function computeStats(logs,now=new Date()){
  const valid=Array.isArray(logs)?logs.filter(x=>x&&Number.isFinite(Number(x.duration))&&Number(x.duration)>=0):[];
  const sessions=valid.filter(x=>x.completed!==false);
  const totalSec=valid.reduce((a,b)=>a+Number(b.duration),0);
  const allDays=new Set(sessions.map(x=>dayKey(x.endedAt)).filter(Boolean));
  const cursor=new Date(now.getFullYear(),now.getMonth(),now.getDate());
  if(!allDays.has(dayKey(cursor)))cursor.setDate(cursor.getDate()-1);
  let streak=0;
  while(allDays.has(dayKey(cursor))&&streak<5000){streak++;cursor.setDate(cursor.getDate()-1)}
  const last7=[];
  for(let i=6;i>=0;i--){
    const date=new Date(now.getFullYear(),now.getMonth(),now.getDate()-i),key=dayKey(date);
    const sec=valid.filter(x=>dayKey(x.endedAt)===key).reduce((a,b)=>a+Number(b.duration),0);
    last7.push({key,label:date.toLocaleDateString("en",{weekday:"short"}),seconds:sec});
  }
  return {sessions:sessions.length,totalSec,streak,last7};
}
export function encodeWorkout(w){
  const v=normalizeWorkout(w), payload={v:1,w:{name:v.name,type:v.type,category:v.category,work:v.work,rest:v.rest,rounds:v.rounds,sets:v.sets,setRest:v.setRest,warmup:v.warmup,cooldown:v.cooldown,finalRest:v.finalRest,exercises:v.exercises}};
  const bytes=new TextEncoder().encode(JSON.stringify(payload));let binary="";
  bytes.forEach(b=>{binary+=String.fromCharCode(b)});
  return btoa(binary).replace(/\+/g,"-").replace(/\//g,"_").replace(/=+$/,"");
}
export function decodeWorkout(s){
  if(typeof s!=="string"||s.length>14000)throw Error("Invalid shared workout");
  const base=s.replace(/-/g,"+").replace(/_/g,"/");
  const binary=atob(base),bytes=Uint8Array.from(binary,c=>c.charCodeAt(0));
  const obj=JSON.parse(new TextDecoder().decode(bytes));
  if(obj.v!==1||!obj.w||typeof obj.w!=="object")throw Error("Unsupported shared workout");
  return normalizeWorkout({...obj.w,id:"shared-"+Date.now()});
}
