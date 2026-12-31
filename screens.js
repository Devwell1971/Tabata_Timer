import {BUILT_INS,DEFAULT_SETTINGS,n,normalizeWorkout,compileWorkout,segmentAt,formatClock,formatTime,computeStats,encodeWorkout,decodeWorkout} from "./core.js";

const STORE="tempo-fit-web-v1";
const $=s=>document.querySelector(s);
const $$=s=>Array.from(document.querySelectorAll(s));
const icon=(name,cl="")=>"<svg class='"+cl+"' aria-hidden='true'><use href='#i-"+name+"'></use></svg>";
const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const attrs=(name,val)=>"data-"+name+"='"+esc(val)+"'";
const pill=(label,color="peach")=>"<span class='chip "+color+"'>"+icon(label)+"</span>";
const presets=BUILT_INS.map(x=>normalizeWorkout(x));
const QUICK_TYPES={basic:"Basic",stopwatch:"Stopwatch",tabata:"Tabata",hiit:"HIIT",emom:"EMOM",custom:"Custom",circuit:"Circuit",runwalk:"Run / walk",amrap:"AMRAP"};
const QUICK_PRESETS={tabata:"tabata-classic",hiit:"hiit-burner",emom:"emom-strength",circuit:"full-body-circuit",runwalk:"run-walk",amrap:"amrap-12"};
function newId(){return "my-"+Date.now()+"-"+Math.random().toString(36).slice(2,10)}
function quickWorkout(type){return normalizeWorkout(presets.find(w=>w.id===QUICK_PRESETS[type])||{name:"Custom intervals",type:"custom",work:40,rest:20,rounds:8,sets:1});}
function normalizedQuick(x){
 if(!x||typeof x.id!=="string"||x.id.length>=100)return null;
 const type=Object.hasOwn(QUICK_TYPES,x.type)?x.type:"basic";
 const name=String(x.name||"").trim().slice(0,60);
 if(type==="basic"){
   if(!Number.isFinite(Number(x.seconds)))return null;
   const seconds=n(x.seconds,1,36059,60);return {id:x.id,type,name:name||formatTime(seconds),seconds};
 }
 if(type==="stopwatch")return {id:x.id,type,name:name||"Stopwatch"};
 if(!x.workout||typeof x.workout!=="object")return null;
 const workout=normalizeWorkout({...x.workout,id:x.id,name:name||x.workout.name||QUICK_TYPES[type],type});
 return {id:x.id,type,name:workout.name,workout};
}
const defaultTimes=[
 {id:"quick-30",type:"basic",name:"30 seconds",seconds:30},
 {id:"quick-tabata",type:"tabata",name:"Tabata Classic",workout:quickWorkout("tabata")},
 {id:"quick-hiit",type:"hiit",name:"HIIT Burner",workout:quickWorkout("hiit")}
].map(normalizedQuick);
function normalizeTimes(value){
 if(!Array.isArray(value))return structuredClone(defaultTimes);
 const seen=new Set(),out=[];
 for(const raw of value){const qt=normalizedQuick(raw);if(qt&&!seen.has(qt.id)){seen.add(qt.id);out.push(qt)}}
 return out;
}
const defaults={settings:{...DEFAULT_SETTINGS},quickTimes:defaultTimes,custom:[],favorites:["tabata-classic","hiit-burner"],history:[]};
function load(){
 try{
  const value=JSON.parse(localStorage.getItem(STORE)||"null");
  if(!value||typeof value!=="object")return structuredClone(defaults);
  const raw=value.settings&&typeof value.settings==="object"?value.settings:{};
  const settings={...DEFAULT_SETTINGS,...raw};
  settings.volume=n(settings.volume,0,100,65);
  if(!["light","dark","system"].includes(settings.theme))settings.theme="light";
  if(!["camp","beep","chime"].includes(settings.soundTheme))settings.soundTheme="camp";
  const custom=Array.isArray(value.custom)?value.custom.map(normalizeWorkout).filter(x=>x.id!=="custom"):[];
  const history=Array.isArray(value.history)?value.history.slice(0,500).filter(x=>x&&typeof x.name==="string"&&Number.isFinite(Number(x.duration))&&Number(x.duration)>=0&&Number(x.duration)<=86400).map(x=>({id:String(x.id||""),name:x.name.slice(0,65),duration:Number(x.duration),endedAt:String(x.endedAt||""),completed:x.completed!==false,type:String(x.type||"custom")})):[];
  return {settings,quickTimes:normalizeTimes(value.quickTimes),custom,favorites:Array.isArray(value.favorites)?value.favorites.filter(x=>typeof x==="string"):[],history};
 }catch{return structuredClone(defaults)}
}
function routeState(...args){try{history.replaceState(...args)}catch{}}
const data=load();
const state={view:"home",libraryFilter:"all",selected:normalizeWorkout(presets[0]),basicDuration:300,basicDirection:"down",builder:null,builderEditId:null,toastTimer:0,focus:false,mini:false,tab:"",imported:null};
let session=null,clockInterval=null,audioCtx=null,wakeLock=null,unlockTimer=0;
const titleFor={home:"Home",timers:"Timers",workouts:"Workouts",builder:"Workout builder",stats:"Stats",settings:"Settings",coach:"Coach display"};
const allWorkouts=()=>[...presets,...data.custom];
const byId=id=>allWorkouts().find(w=>w.id===id);
const isFavorite=id=>data.favorites.includes(id);
const persist=()=>{try{localStorage.setItem(STORE,JSON.stringify(data))}catch{toast("Browser storage unavailable; changes may not persist.")}};
function toast(msg){const e=$("#toast");if(!e)return;e.textContent=msg;e.hidden=false;clearTimeout(state.toastTimer);state.toastTimer=setTimeout(()=>{e.hidden=true},3500)}
function applyTheme(){const dark=data.settings.theme==="dark"||(data.settings.theme==="system"&&matchMedia("(prefers-color-scheme: dark)").matches);document.documentElement.classList.toggle("dark-mode",dark);document.documentElement.classList.toggle("large-text",!!data.settings.largeType);
 document.querySelector('meta[name="theme-color"]').content=dark?"#0c0c1d":"#f8f7ff";
 const switcher=$('[data-action="theme"]');
 switcher.innerHTML=icon(dark?"sun":"moon");
 switcher.setAttribute("aria-label",dark?"Use light mode":"Use dark mode");
}
function nav(view){if(!titleFor[view])view="home";if(view!=="coach"&&document.fullscreenElement)document.exitFullscreen().catch(()=>{});state.view=view;state.focus=false;closeDialog();routeState(null,"","#"+view);render();window.scrollTo({top:0,behavior:"auto"})}
function header(eyebrow,title,subtitle,right=""){return "<div class='heading-row'><div><p class='eyebrow'>"+esc(eyebrow)+"</p><h1>"+esc(title)+"</h1>"+(subtitle?"<p class='lead'>"+esc(subtitle)+"</p>":"")+"</div>"+right+"</div>"}
function section(title,action="",actionName=""){return "<div class='section-title'><h2>"+esc(title)+"</h2>"+(action?"<button class='link' data-action='"+esc(actionName)+"'>"+esc(action)+" →</button>":"")+"</div>"}
function tile(title,subtitle,color,ic,action,id="",wide=false){return "<button class='quick-card "+color+(wide?" wide":"")+"' data-action='"+action+"' "+(id?attrs("id",id):"")+"><span class='quick-icon "+color+"'>"+icon(ic)+"</span><span><strong>"+esc(title)+"</strong><small style='display:block'>"+esc(subtitle)+"</small></span>"+icon("chevron","arrow")+"</button>"}
function numberField(label,name,value,min,max,unit="sec"){return "<div class='field'><label for='"+name+"'>"+esc(label)+"</label><input class='input' type='number' id='"+name+"' name='"+name+"' min='"+min+"' max='"+max+"' step='1' inputmode='numeric' value='"+esc(value)+"'><small class='input-help'>"+esc(unit)+"</small></div>"}
function choice(value,label,selected){return "<option value='"+esc(value)+"'"+(value===selected?" selected":"")+">"+esc(label)+"</option>"}
function toggle(name,title,sub,checked,setting=true){return "<div class='switch-row'><div><strong>"+(title==="Sound"?icon("sound")+" ":"")+esc(title)+"</strong>"+(sub?"<p>"+esc(sub)+"</p>":"")+"</div><label class='switch'><input type='checkbox' "+(setting?attrs("setting",name):attrs("local-toggle",name))+(checked?" checked":"")+" aria-label='"+esc(title)+"'><span></span></label></div>"}
function navActive(){ $$("[data-nav]").forEach(el=>{const active=el.getAttribute("data-nav")===state.view;el.classList.toggle("active",active);if(active)el.setAttribute("aria-current","page");else el.removeAttribute("aria-current")});}
function shortWork(w){return formatTime(w.work)+" work · "+formatTime(w.rest)+" rest · "+w.rounds+" rounds"}
function latest(){return data.history.slice(0,3)}
function colorFor(type){return type==="hiit"?"peach":type==="tabata"?"red":type==="emom"?"blue":type==="circuit"?"purple":type==="runwalk"?"green":"peach"}
function iconFor(type){return type==="hiit"?"bolt":type==="tabata"?"layers":type==="emom"?"list":type==="runwalk"?"activity":type==="circuit"?"activity":type==="basic"?"clock":"settings"}
function quickTimeCard(t){
 const isInterval=!!t.workout;
 const total=isInterval?compileWorkout(t.workout).total:t.seconds;
 const clock=t.type==="stopwatch"?"00:00":formatClock(total);
 const type=QUICK_TYPES[t.type]||"Basic";
 const detail=isInterval?`${formatTime(t.workout.work)} / ${formatTime(t.workout.rest)} · ${t.workout.rounds}r${t.workout.sets>1?" × "+t.workout.sets:""}`:t.type==="stopwatch"?"Count up":"Countdown";
 const color=t.type==="tabata"?"red":t.type==="hiit"?"peach":t.type==="emom"?"blue":t.type==="runwalk"?"green":"purple";
 return `<article class="saved-time typed-time ${color}"><button class="saved-time-main" data-action="choose-time" data-id="${esc(t.id)}" aria-label="Load ${esc(t.name)}"><span class="quick-type">${esc(type)}</span><b data-long="${clock.length>5}">${clock}</b><small class="quick-name">${esc(t.name)}</small><span class="quick-detail">${esc(detail)}</span></button><button class="saved-time-edit" data-action="edit-time" data-id="${esc(t.id)}" aria-label="Edit ${esc(t.name)}">${icon("pencil")}</button></article>`;
}
function quickTimesUI(all=false){
 const items=all?data.quickTimes:data.quickTimes.slice(0,3);
 return `<section class="saved-times"><div class="section-title"><h2>My quick times</h2><button class="link" data-action="add-time">${icon("plus")} Add time</button></div>
 <div class="saved-time-grid">${items.map(quickTimeCard).join("")}
 ${!items.length?`<button class="saved-time empty-time" data-action="add-time">${icon("plus")} Save your first time</button>`:""}</div>
 ${!all?`<button class="link all-times-link" data-action="all-times">All saved times (${data.quickTimes.length}) ${icon("chevron")}</button>`:""}</section>`;
}
function renderHome(){
 const s=computeStats(data.history);
 let latestRows=latest().map(x=>"<button class='recent-workout' data-action='history-detail' "+attrs("id",x.id)+">"+pill(iconFor(x.type),colorFor(x.type))+"<span><strong>"+esc(x.name)+"</strong><small>"+new Date(x.endedAt).toLocaleDateString()+" · "+formatTime(x.duration)+"</small></span>"+icon("chevron","end-arrow")+"</button>").join("");
 if(!latestRows)latestRows="<div class='empty-state' style='padding:25px'><p>Your completed sessions will appear here.</p></div>";
 return `<div class="home-grid"><div class="home-left">
 ${quickTimesUI()}
 <section><div class="section-title"><h2>Quick start</h2><button class="link" data-nav="timers">All timers ${icon("chevron")}</button></div>
 <div class="quick-grid">
 ${tile("Basic Timer","Countdown or stopwatch","purple","clock","basic")}
 ${tile("Tabata","20s work · 10s rest","red","layers","preset","tabata-classic")}
 ${tile("HIIT","40s work · 20s rest","peach","bolt","preset","hiit-burner")}
 ${tile("EMOM","Every minute on the minute","blue","list","preset","emom-strength")}
 ${tile("Custom intervals","Build your own workout","purple","sliders","new-workout","",true)}
 </div></section></div>
 <div class="home-right">
 <section class="card"><div class="section-title"><h2>Training stats</h2><button class="link" data-action="stats">View stats ${icon("chevron")}</button></div>
 <div class="mini-stats">${[[s.streak,"Day streak"],[s.sessions,"Sessions"],[formatTime(s.totalSec),"Training time"],[data.custom.length,"Custom workouts"]].map(([num,label])=>`<div><b>${num}</b><small>${label}</small></div>`).join("")}</div></section>
 <section class="card fast"><div class="workout-head">${pill("layers","red")}<div><h3>Tabata Classic</h3><small>20s work · 10s rest · 8 rounds</small></div></div>
 <button class="btn btn-primary" data-action="quick-tabata">${icon("play")} Start Tabata</button></section>
 <section class="card"><h3>Recent activity</h3>${latestRows}</section></div></div>`;
}
let timeEdit=null;
function manualTimeFields(value){return `<div class="time-numeric"><label>Minutes<input id="time-minutes" class="input" type="text" inputmode="numeric" pattern="[0-9]*" maxlength="3" value="${Math.floor(value/60)}"></label><span>:</span><label>Seconds<input id="time-seconds" class="input" type="text" inputmode="numeric" pattern="[0-9]*" maxlength="3" value="${String(value%60).padStart(2,"0")}"></label></div>
 <p class="time-preview" id="time-preview">${formatClock(value)}</p>
 <div class="time-preset-grid">${[15,30,45,60].map(v=>`<button type="button" class="time-preset" data-action="time-choice" data-id="${v}">${v}s</button>`).join("")}</div>
 <div class="time-adjust-grid"><button type="button" class="time-preset" data-action="time-step" data-id="-15">−15s</button><button type="button" class="time-preset" data-action="time-step" data-id="15">+15s</button></div>`;}
function openTimeEditor(kind,id=""){
 if(session){toast("Reset your current timer before editing.");return}
 const value=kind==="basic"?state.basicDuration:state.selected[kind];
 const min=kind==="rest"?0:1,max=kind==="basic"?36059:3600;
 timeEdit={kind,id,min,max};
 dialog(kind==="basic"?"Set time":kind==="work"?"Set work time":"Set rest time",
 `<form id="time-edit-form" class="time-editor">${manualTimeFields(value)}<button type="submit" class="btn btn-primary time-save">Set time</button></form>`);
 const field=$("#time-seconds");field.focus();field.select();
}
function quickIntervalFields(w){
 return `<div class="form-grid quick-interval-fields">
 ${numberField("Work","quick-work",w.work,1,3600,"seconds")}${numberField("Rest","quick-rest",w.rest,0,3600,"seconds")}
 ${numberField("Rounds","quick-rounds",w.rounds,1,99,"per set")}${numberField("Sets","quick-sets",w.sets,1,20,"total")}
 </div><div class="quick-total"><span>Total duration</span><strong id="quick-total">${formatTime(compileWorkout(w).total)}</strong></div>
 <details class="quick-advanced"><summary>Advanced settings</summary><div class="form-grid">
 ${numberField("Warm-up","quick-warmup",w.warmup,0,3600,"seconds")}${numberField("Cool-down","quick-cooldown",w.cooldown,0,3600,"seconds")}${numberField("Set break","quick-setRest",w.setRest,0,3600,"seconds")}
 </div><label class="quick-final"><input type="checkbox" id="quick-finalRest" ${w.finalRest?"checked":""}> Include rest after final round</label>
 <label class="field" for="quick-exercises">Exercise names (one per line)<textarea id="quick-exercises" class="textarea" rows="3" maxlength="2500">${esc(w.exercises.join("\n"))}</textarea></label></details>`;
}
function quickFields(type,value){
 if(type==="basic")return manualTimeFields(value?.seconds??60);
 if(type==="stopwatch")return '<p class="muted-note">Counts up from zero. No countdown duration required.</p>';
 return quickIntervalFields(value?.workout||quickWorkout(type));
}
function openQuickEditor(id="",prefill=null){
 const saved=data.quickTimes.find(x=>x.id===id);
 const value=saved||prefill||{type:"basic",name:"",seconds:60};
 const type=value.type||"basic";
 timeEdit={kind:"saved",id,min:1,max:36059,type,drafts:{[type]:structuredClone(value)}};
 dialog(saved?"Edit quick time":"Add a quick time",
 `<form id="time-edit-form" class="time-editor quick-editor">
 <label class="time-name-label" for="quick-type">Timer type</label><select class="select" id="quick-type">${Object.entries(QUICK_TYPES).map(([key,label])=>choice(key,label,type)).join("")}</select>
 <label class="time-name-label" for="time-name">Name (optional)</label><input class="input" id="time-name" maxlength="60" value="${esc(value.name||"")}" placeholder="e.g. Morning Tabata">
 <div id="quick-fields" class="quick-fields">${quickFields(type,value)}</div>
 <button type="submit" class="btn btn-primary time-save">Save time</button>
 ${saved?`<button type="button" class="link delete-time" data-action="delete-time" data-id="${esc(id)}">${icon("trash")} Delete saved time</button>`:""}
 </form>`);
}
function quickDraft(type){
 if(type==="basic")return {seconds:timeValue()};
 if(type==="stopwatch")return {};
 const old=timeEdit.drafts[type]?.workout||quickWorkout(type),read=(key)=>$("#quick-"+key)?.value;
 return {workout:normalizeWorkout({...old,type,work:read("work"),rest:read("rest"),rounds:read("rounds"),sets:read("sets"),warmup:read("warmup"),cooldown:read("cooldown"),setRest:read("setRest"),finalRest:$("#quick-finalRest").checked,exercises:$("#quick-exercises").value.split(/\r?\n/).map(x=>x.trim()).filter(Boolean)})};
}
function changeQuickType(type){
 if(timeEdit?.kind!=="saved"||!Object.hasOwn(QUICK_TYPES,type))return;
 timeEdit.drafts[timeEdit.type]=quickDraft(timeEdit.type);timeEdit.type=type;
 $("#quick-fields").innerHTML=quickFields(type,timeEdit.drafts[type]);
}
function updateQuickTotal(){
 if(timeEdit?.kind!=="saved"||!$("#quick-total"))return;
 $("#quick-total").textContent=formatTime(compileWorkout(quickDraft(timeEdit.type).workout).total);
}
function timeValue(){
 if(!timeEdit)return 1;
 const m=Number($("#time-minutes")?.value||0),sec=Number($("#time-seconds")?.value||0);
 return n(m*60+sec,timeEdit.min,timeEdit.max,timeEdit.min);
}
function showTimeValue(value){
 if(!$("#time-minutes"))return;
 value=n(value,timeEdit.min,timeEdit.max,timeEdit.min);
 $("#time-minutes").value=Math.floor(value/60);$("#time-seconds").value=String(value%60).padStart(2,"0");
 $("#time-preview").textContent=formatClock(value);
}
function saveTimeEditor(){
 if(!timeEdit)return;
 const {kind,id}=timeEdit;
 if(kind==="saved"){
   const type=timeEdit.type,draft=quickDraft(type),entered=String($("#time-name")?.value||"").trim().slice(0,60);
   const name=entered||(type==="basic"?formatTime(draft.seconds):QUICK_TYPES[type]);
   const saved=normalizedQuick({id:id||newId(),name,type,...draft});
   if(!saved)return;
   if(id)data.quickTimes=data.quickTimes.map(x=>x.id===id?saved:x);else data.quickTimes.unshift(saved);
   persist();
 }else if(!session){
   const v=timeValue();if(kind==="basic")state.basicDuration=v;
   else state.selected=normalizeWorkout({...state.selected,[kind]:v});
 }
 closeDialog();render();
 if(kind==="saved")toast("Quick time saved.");
}
function openAllTimes(){
 dialog("All saved times",quickTimesUI(true));
}
function openRoundsEditor(){
 if(session)return;
 dialog("Set rounds",`<form id="rounds-edit-form" class="time-editor"><label class="time-name-label" for="rounds-value">Rounds per set</label><input class="input rounds-input" id="rounds-value" type="text" inputmode="numeric" pattern="[0-9]*" maxlength="2" value="${state.selected.rounds}"><div class="time-adjust-grid"><button type="button" class="time-preset" data-action="round-step" data-id="-1">−1</button><button type="button" class="time-preset" data-action="round-step" data-id="1">+1</button></div><button class="btn btn-primary time-save" type="submit">Set rounds</button></form>`);
 $("#rounds-value").focus();$("#rounds-value").select();
}
function intervalBoxes(w){
 return `<div class="interval-boxes" aria-label="Interval settings">${[["work","Work",formatClock(w.work)],["rest","Rest",formatClock(w.rest)],["rounds","Rounds",w.rounds]].map(([key,label,value])=>`<button type="button" class="interval-box ${key}" data-action="edit-interval" data-id="${key}" ${session?"disabled":""}><small>${label}</small><b>${value}</b>${!session?icon("pencil"):""}</button>`).join("")}</div>`;
}
function renderTabs(){
 return "<div class='pilltabs' role='group' aria-label='Timer type'>"+
 ["basic","tabata","hiit","emom","custom"].map(k=>"<button type='button' class='"+(state.tab===k?"active":"")+"' data-action='timer-tab' "+attrs("id",k)+">"+({basic:"Basic",tabata:"Tabata",hiit:"HIIT",emom:"EMOM",custom:"Custom"}[k])+"</button>").join("")+"</div>";
}
function svgRing(){return "<svg viewBox='0 0 240 240' aria-hidden='true'><defs><linearGradient id='progress' x1='0' y1='1' x2='1' y2='0'><stop class='start-stop'/><stop offset='.52' class='mid-stop'/><stop offset='1' class='end-stop'/></linearGradient></defs><circle class='ring-bg' cx='120' cy='120' r='105' fill='none'/><circle class='ring-fill' id='ring-fill' cx='120' cy='120' r='105' fill='none' stroke-dasharray='659.73' stroke-dashoffset='0'/></svg>"}
function viewSnapshot(){
 if(!session)return null;
 const elapsed=session.running?(performance.now()-session.origin)/1000:session.elapsed;
 if(session.mode==="basic"){
   const remaining=session.direction==="up"?elapsed:Math.max(0,session.duration-elapsed);
   const done=session.direction==="down"&&elapsed>=session.duration;
   return {index:0,elapsed,remaining,progress:session.direction==="up"?1:Math.max(0,1-elapsed/session.duration),label:"Basic timer",kind:done?"done":"work",round:"Count "+(session.direction==="up"?"up":"down"),next:"",nextSeconds:0,done};
 }
 const idx=segmentAt(session.plan.segments,elapsed),done=idx>=session.plan.segments.length;
 const seg=done?session.plan.segments[session.plan.segments.length-1]:session.plan.segments[Math.max(0,idx)];
 const next=done?null:session.plan.segments[idx+1];
 return {index:idx,elapsed,remaining:done?0:Math.max(0,seg.end-elapsed),progress:done?0:Math.max(0,Math.min(1,(seg.end-elapsed)/seg.seconds)),label:done?"Well done!":seg.label,kind:done?"done":seg.kind,round:done?"Session complete":seg.set?((session.plan.workout.sets>1?`Set ${seg.set}/${session.plan.workout.sets} · `:"")+`Round ${seg.round} of ${session.plan.workout.rounds}`):seg.label,next:next?next.label:"Finished",nextSeconds:next?next.seconds:0,done};
}
function timerUI(){
 const snap=viewSnapshot(), w=state.selected, basic=state.tab==="basic", up=state.basicDirection==="up";
 const plan=basic?null:session?.plan||compileWorkout(w);
 const seg=plan?.segments[snap?.index||0], next=plan?.segments[(snap?.index||0)+1];
 const phase=snap?.kind||"ready";
 const value=basic?(up?Math.floor(snap?.elapsed||0):snap?.remaining??state.basicDuration):snap?.remaining??seg.seconds;
 const primary=!session?"start":snap.done?"restart":session.running?"pause":"resume";
 const current=snap?.done||phase==="cooldown"?w.rounds:seg?.round||0;
 const dots=Array.from({length:Math.min(w.rounds,20)},(_,i)=>`<span class="${i<Math.ceil(current*Math.min(20,w.rounds)/w.rounds)?"filled":""}"></span>`).join("");
 const editable=!session&&(!basic||!up);
 const phaseName={warmup:"Warm up",cooldown:"Cool down",setrest:"Set break",done:"Complete"}[phase]||phase;
 const exercise=!session&&seg?.kind==="warmup"?"Warm up":seg&&["work","rest"].includes(phase)&&seg.label.toLowerCase()!==phase?seg.label:"";
 return `<div class="timer-surface ${phase}" data-kind="${basic?"basic":"interval"}" id="timer-surface">
 ${basic?`<div class="pilltabs direction">${["down","up"].map(v=>`<button data-action="basic-direction" data-id="${v}" class="${state.basicDirection===v?"active":""}">Count ${v}</button>`).join("")}</div>`:
 `<div class="timer-subtitle" id="timer-round">${esc(snap?.round||(w.warmup?"Get ready":`Round 1 of ${w.rounds}`))}</div>
 <div class="round-dots" id="progress-dots" aria-hidden="true">${dots}</div>`}
 ${!basic?intervalBoxes(w):""}
 <div class="timer-ring">${svgRing()}<div class="timer-ring-content">
 <div id="timer-title">${esc(exercise)}</div>
 <div class="timer-count" id="timer-digits" data-long="${value>5999}">${formatClock(value)}</div>
 <div class="phase-label" id="timer-phase">${phaseName.toUpperCase()}</div></div>
 ${editable?`<button class="ring-edit-overlay" data-action="edit-circle" aria-label="${basic?"Edit countdown time":"Edit work time"}"><span>${icon("pencil")} Tap to edit</span></button>`:""}</div>
 ${basic?(!session&&!up?`<div class="adjust"><button data-action="adjust" data-id="-15">−15s</button><button class="set-time-main" data-action="setup">${icon("pencil")} Set time</button><button data-action="adjust" data-id="15">+15s</button></div>`:""):
 `<div class="timer-next ${next?.kind||""}"><span>${next?`Next: ${esc(next.label)}`:snap?.done?"Workout complete":"Final interval"}</span><b id="timer-next">${next?formatClock(next.seconds):""}</b></div>`}
 <button class="btn btn-primary" id="timer-primary" data-action="${primary}">${icon(primary==="pause"?"pause":"play")} ${{start:"Start",pause:"Pause",resume:"Resume",restart:"Start again"}[primary]}</button>
 <div class="timer-controls">
 <button class="btn timer-reset-button" data-action="reset-timer" aria-label="Reset timer">${icon("reset")} Reset</button>
 ${session&&!snap.done?`<button class="btn" data-action="${basic?"lap":"skip"}">${icon(basic?"flag":"skip")} ${basic?"Lap":"Skip"}</button>`:""}
 </div>
 ${basic&&session?`<div class="lap-row"><span>${session.laps.length} laps</span>${up?'<button class="link" data-action="finish-basic">Finish &amp; save</button>':'<span>Elapsed <b id="elapsed"></b></span>'}</div>`:""}
 ${basic?toggle("sound","Sound","",data.settings.sound):""}
 <div class="tools">
 ${!session?`<button class="link" data-action="save-current-quick">${icon("plus")} Save quick time</button>`:""}${!session&&!basic?`<button class="link" data-action="setup">${icon("sliders")} Edit intervals</button>`:""}${session?`<button class="link" data-action="focus-lock">${icon("lock")} Focus lock</button>`:""}
 <button data-action="coach" class="link">${icon("expand")} Coach display</button></div>
 </div>`;
}
// Keep the selected setup when this tab reloads, without resuming an old session.
function rememberSetup(){
 routeState({tab:state.tab,selected:state.selected,basicDuration:state.basicDuration,basicDirection:state.basicDirection},"");
}
function renderTimers(){
 rememberSetup();
 if(!state.tab)state.tab="tabata";
 const basic=state.tab==="basic";
 const workout=state.selected;
 const stats=compileWorkout(workout);
 const locked=!!session;
 const status=locked?(viewSnapshot()?.done?"Completed":session.running?"Running":"Paused"):"";
 const right=basic&&state.basicDirection==="up"?"":basic?(!locked?quickTimesUI():""):[
 
 "<div class='card config-card'><div class='section-title'><h3>Workout setup</h3>"+(locked?"<span class='muted-note'>"+status+"</span>":"<button class='link' data-action='builder-from-selected'>Advanced →</button>")+"</div>",
 "<div class='field'><label for='chosen-workout'>Preset</label><select class='select' id='chosen-workout' "+(locked?"disabled":"")+">"+(!allWorkouts().some(x=>x.id===workout.id)?choice(workout.id,workout.name,true):"")+allWorkouts().map(x=>choice(x.id,x.name,x.id===workout.id)).join("")+"</select></div>",
 "<div class='form-grid' style='margin-top:17px'>",
 numberField("Sets","cfg-sets",workout.sets,1,20,"total"),
 "</div><label class='switch-row'><span><strong>Rest after final round</strong><p>Include a rest after the last work interval.</p></span><span class='switch'><input id='cfg-finalrest' type='checkbox' "+(workout.finalRest?"checked":"")+" "+(locked?"disabled":"")+"><span></span></span></label><div class='label-divider'></div><div class='switch-row'><strong>Total duration</strong><strong id='config-total'>"+formatTime(stats.total)+"</strong></div><p class='muted-note'>Use Advanced to set a warm-up, cooldown, set breaks and exercise names.</p>"+(!locked?"<button class='btn btn-secondary wide-btn simple-name' data-action='builder-from-selected'>"+icon("plus")+" Save / edit custom workout</button><button class='btn btn-secondary back-dial' data-action='dial'>Back to timer</button>":"")+"</div>"
 ].join("");
 const right2="<div class='card config-card'><h3>Audio & focus</h3>"+
 (basic?"":toggle("sound","Interval sounds","Camp horn, chimes or beeps",data.settings.sound))+
 toggle("voice","Voice coach","Announce interval changes",data.settings.voice)+
 toggle("haptics","Vibration","When supported by your device",data.settings.haptics)+
 "<button class='btn btn-secondary' data-action='test-sound' style='width:100%;margin-top:18px'>"+icon("sound")+" Test sound</button></div>";
 const title=basic?"Basic Timer":({tabata:"Tabata",hiit:"HIIT",emom:"EMOM"}[state.tab]||workout.name);
 return `<div class="timer-layout"><div class="instrument">
 <div class="timer-heading"><button class="icon-btn" data-nav="home" aria-label="Back to home">${icon("chevron")}</button>
 <h1>${esc(title)}</h1><button class="icon-btn" data-action="sound" aria-label="${data.settings.sound?"Mute sounds":"Enable sounds"}">${icon(data.settings.sound?"sound":"mute")}</button></div>
 ${timerUI()}</div><aside class="timer-config">
 ${locked?"":renderTabs()}${right}${right2}
 <div class="inline-info">Keep this page open and your device awake for reliable audio. Background playback depends on your browser.</div></aside></div>`;
}
function renderWorkoutCard(w){
 const fav=isFavorite(w.id),own=data.custom.some(x=>x.id===w.id);
 return "<article class='card workout-card'><div class='workout-head'>"+pill(iconFor(w.type),colorFor(w.type))+
 "<button class='icon-btn "+(fav?"active":"")+"' aria-label='"+(fav?"Remove from":"Add to")+" favorites' title='"+(fav?"Remove favorite":"Add favorite")+"' data-action='favorite' "+attrs("id",w.id)+">"+icon("heart")+"</button></div>"+
 "<h3>"+esc(w.name)+"</h3><div class='desc'>"+esc(shortWork(w))+"</div>"+
 "<div class='workout-actions'><button class='btn btn-small btn-primary' data-action='open-workout' "+attrs("id",w.id)+">"+icon("play")+" Open</button>"+
 "<button class='icon-btn' aria-label='Duplicate or edit' data-action='edit-workout' "+attrs("id",w.id)+">"+icon("pencil")+"</button>"+
 "<button class='icon-btn' aria-label='Share workout' data-action='share-workout' "+attrs("id",w.id)+">"+icon("share")+"</button>"+
 (own?"<button class='icon-btn' aria-label='Delete workout' data-action='delete-workout' "+attrs("id",w.id)+">"+icon("trash")+"</button>":"")+"</div></article>";
}
function renderWorkouts(){
 const filter=state.libraryFilter;
 const list=allWorkouts().filter(w=>filter==="favorites"?isFavorite(w.id):filter==="mine"?data.custom.some(x=>x.id===w.id):true);
 return quickTimesUI()+header("YOUR WORKOUT LIBRARY","Workouts & presets","Start with a proven format, or create something entirely yours.",
 "<button class='btn btn-primary' data-action='new-workout'>"+icon("plus")+" New workout</button>")+
 "<div class='library-toolbar'><div class='pilltabs'>"+["all","favorites","mine"].map(x=>"<button data-action='library-filter' "+attrs("id",x)+" class='"+(filter===x?"active":"")+"'>"+({all:"All workouts",favorites:"Favorites",mine:"My workouts"}[x])+"</button>").join("")+"</div><span class='muted-note'>"+list.length+" workouts</span></div>"+
 (list.length?"<div class='library-grid'>"+list.map(renderWorkoutCard).join("")+"</div>":"<div class='card empty-state'>"+pill("layers","peach")+"<h3>Nothing here yet</h3><p>Save or favourite a workout to see it here.</p><button class='btn btn-primary' data-action='new-workout'>Create workout</button></div>");
}
function renderBuilder(){
 const w=state.builder||normalizeWorkout({name:"My interval workout",type:"custom",category:"Custom",work:40,rest:20,rounds:8,sets:1,warmup:120,cooldown:120,setRest:60});
 const p=compileWorkout(w);
 return header("BUILD YOUR WORKOUT",state.builderEditId?"Edit workout":"Create your perfect session","Customise every stage, then save it for next time.")+
 "<div class='builder-layout'><form class='card' id='builder-form' data-form='builder'>"+
 "<h3>Workout details</h3><div class='form-grid'><div class='field' style='grid-column:1/-1'><label for='b-name'>Workout name</label><input class='input' maxlength='65' name='name' id='b-name' required value='"+esc(w.name)+"' placeholder='e.g. Full Body Circuit'></div>"+
 "<div class='field' style='grid-column:1/-1'><label for='b-category'>Category</label><select class='select' name='category' id='b-category'>"+["Custom","HIIT","Strength","Cardio","Running","Mobility","Boxing"].map(x=>choice(x,x,x===w.category)).join("")+"</select></div></div>"+
 "<p class='group-title'>Structure</p><div class='form-grid'>"+
 numberField("Warm-up","warmup",w.warmup,0,3600)+
 numberField("Work","work",w.work,1,3600)+
 numberField("Rest","rest",w.rest,0,3600)+
 numberField("Rounds / set","rounds",w.rounds,1,99,"rounds")+
 numberField("Sets","sets",w.sets,1,20,"sets")+
 numberField("Set break","setRest",w.setRest,0,3600)+
 numberField("Cooldown","cooldown",w.cooldown,0,3600)+
 "</div><label class='switch-row' style='margin-top:14px'><span><strong>Include final rest</strong><p>Add a rest period after the final work interval.</p></span><span class='switch'><input type='checkbox' name='finalRest' value='on' id='b-finalrest' "+(w.finalRest?"checked":"")+"><span></span></span></label><p class='group-title'>Exercise names (optional)</p><div class='field'><label for='b-exercises'>One name per line. Rotates through rounds.</label><textarea class='textarea' id='b-exercises' name='exercises' placeholder='Squats&#10;Push-ups&#10;Lunges'>"+esc(w.exercises.join("\n"))+"</textarea></div>"+
 "<div class='builder-actions'><button type='submit' class='btn btn-primary'>"+icon("check")+" Save workout</button><button type='button' class='btn btn-secondary' data-action='cancel-builder'>Cancel</button></div></form>"+
 "<div class='builder-preview card'><h3>Session preview</h3><p class='muted-note'>Estimated total time</p><div class='preview-total' id='builder-duration'>"+formatTime(p.total)+"</div><div class='preview-list'><div class='preview-block'><span><i></i> Warm-up</span><b id='prev-warmup'>"+formatTime(w.warmup)+"</b></div><div class='preview-block'><span><i></i> Work intervals</span><b id='prev-work'>"+w.rounds+" × "+formatTime(w.work)+"</b></div><div class='preview-block rest'><span><i></i> Rest intervals</span><b id='prev-rest'>"+formatTime(w.rest)+"</b></div><div class='preview-block'><span><i></i> Sets</span><b id='prev-sets'>"+w.sets+"</b></div><div class='preview-block cooldown'><span><i></i> Cooldown</span><b id='prev-cooldown'>"+formatTime(w.cooldown)+"</b></div></div>"+
 "<p class='muted-note' style='margin-top:14px'>Set breaks occur between sets. Use Include final rest to add recovery after the last round.</p>"+
 "</div></div>";
}
function renderStats(){
 const s=computeStats(data.history);
 const max=Math.max(60,...s.last7.map(x=>x.seconds));
 const bars=s.last7.map(d=>"<div class='chart-column'><div title='"+esc(d.label)+" · "+formatTime(d.seconds)+"' class='bar' style='height:"+Math.max(2,d.seconds/max*145)+"px'></div><small>"+esc(d.label)+"</small></div>").join("");
 const rows=data.history.slice(0,20).map(x=>"<div class='history-row'>"+pill(iconFor(x.type),colorFor(x.type))+"<span><strong>"+esc(x.name)+"</strong><small>"+new Date(x.endedAt).toLocaleString()+"</small></span><span class='history-right'><b>"+formatTime(x.duration)+"</b><small>"+(x.completed?"Completed":"Partial")+"</small></span></div>").join("");
 return header("YOUR PROGRESS","Every session adds up.","A clear view of the training you've put in.")+
 "<div class='stats-hero'><div class='stat-large cream'>"+pill("flame","peach")+"<b>"+s.streak+"</b><small>Day streak</small></div><div class='stat-large blue'>"+pill("clock","blue")+"<b>"+s.sessions+"</b><small>Completed sessions</small></div><div class='stat-large lavender'>"+pill("chart","purple")+"<b>"+formatTime(s.totalSec)+"</b><small>Total training time</small></div></div>"+
 "<div class='stats-lower'><section class='card'>"+section("Training this week")+
 "<p class='muted-note' style='margin-top:-8px'>"+formatTime(s.last7.reduce((a,b)=>a+b.seconds,0))+" recorded over the past seven days.</p>"+
 "<div class='bar-chart' style='margin-bottom:32px'>"+bars+"</div>"+
 "<div class='inline-info'>Data is saved locally on this device. Export a backup from Settings.</div></section>"+
 "<section class='card'><div class='section-title'><h2>Workout history</h2></div>"+(rows||"<div class='empty-state'><p>Complete a timer to build your history.</p></div>")+"</section></div>";
}
function renderCoach(){
 const s=viewSnapshot(),name=session?(session.mode==="basic"?"Basic timer":session.plan.workout.name):"Your next workout";
 const kind=s?s.kind:"ready";
 return header("LARGE DISPLAY","Coach & studio mode","Big numbers, clear phases, distraction-free timing.",
 "<button data-action='fullscreen' class='btn btn-secondary btn-small'>"+icon("expand")+" Fullscreen</button>")+
 "<section class='coach-page "+esc(kind)+"' id='coach-display'><div class='coach-round' id='coach-round'>"+(s?esc(s.round):"Your next session")+"</div><h2 id='coach-name'>"+esc(name)+"</h2><div class='coach-number' id='coach-digits'>"+(s?formatClock(s.remaining):"00:20")+"</div><div class='coach-label' id='coach-phase'>"+(s?kind.toUpperCase():"READY")+"</div><div class='coach-next' id='coach-next'>"+(s?"Next · "+esc(s.next):"Open a workout and press Start")+"</div><div class='coach-ops'>"+
 "<button class='btn btn-primary' data-action='"+(session?(session.running?"pause":"resume"):"quick-tabata")+"' id='coach-primary'>"+icon(session&&session.running?"pause":"play")+(session?(session.running?" Pause":" Resume"):" Start a Tabata")+"</button>"+
 "<button class='btn btn-secondary' data-action='skip' "+(!session||session.mode==="basic"?"disabled":"")+">"+icon("skip")+" Skip</button>"+
 "<button class='btn btn-secondary' data-action='focus-lock' "+(!session?"disabled":"")+">"+icon("lock")+" Focus lock</button>"+
 "<button class='btn coach-reset-button' data-action='reset-timer' "+(!session?"disabled":"")+">"+icon("reset")+" Reset timer</button></div></section>"+
 "<p class='coach-note'>For a TV or projector, mirror your browser window. Fullscreen does not remotely synchronise another device.</p>";
}
function renderSettings(){
 const settings=data.settings;
 return header("YOUR PREFERENCES","Make it yours.","Adjust the experience to fit your training.")+
 "<div class='settings-grid'><section class='card'><h3>Sound & focus</h3>"+
 toggle("sound","Sounds enabled","Play cues when an interval changes",settings.sound)+
 "<div class='setting-row'><div><strong>Sound style</strong><small>Choose your interval cue</small></div><select class='select' data-setting='soundTheme'>"+choice("camp","Happy camp horn",settings.soundTheme)+choice("beep","Clean beeps",settings.soundTheme)+choice("chime","Soft chimes",settings.soundTheme)+"</select></div>"+
 "<div class='setting-row'><div><strong>Audio volume</strong><small>"+settings.volume+"% of app cue volume</small></div><input class='slider' type='range' min='0' max='100' data-setting='volume' value='"+settings.volume+"' aria-label='Audio volume'></div>"+
 toggle("voice","Voice announcements","Louder voice after the timer cue",settings.voice)+ "<button class='btn btn-secondary' data-action='test-voice' style='margin:6px 0 12px;width:100%'>"+icon("sound")+" Test voice coach</button>"+
 toggle("countdown","Final three-second count","Short beeps before every change",settings.countdown)+
 toggle("haptics","Haptic feedback","Vibrate on compatible devices",settings.haptics)+
 toggle("keepAwake","Keep screen awake","Prevent sleep where browser supports it",settings.keepAwake)+
 "<button class='btn btn-secondary' data-action='test-sound' style='margin-top:18px'>"+icon("sound")+" Test selected sound</button></section>"+
 "<div class='grid'><section class='card'><h3>Appearance</h3><div class='setting-row'><div><strong>Theme</strong><small>Choose a light or dark display</small></div><select class='select' data-setting='theme'>"+choice("light","Light",settings.theme)+choice("dark","Dark",settings.theme)+choice("system","Follow system",settings.theme)+"</select></div>"+
 toggle("largeType","Larger timer numerals","Improve readability during exercise",settings.largeType)+"</section>"+
 "<section class='card'><h3>Your data</h3><p class='muted-note'>This web app works without an account. Your workouts and history are stored in this browser.</p><div class='builder-actions'><button class='btn btn-secondary' data-action='export'>"+icon("download")+" Export backup</button><button class='btn btn-secondary' data-action='import'>"+icon("layers")+" Import backup</button></div><input id='import-file' type='file' accept='application/json,.json' hidden></section>"+
 "<section class='card discover'><h3>Discover FlexiBeast</h3><p class='muted-note'>Training, nutrition and progress tracking.</p><a class='btn btn-primary discover-link' href='https://www.flexibeast.co.uk' target='_blank' rel='noopener noreferrer'>Visit FlexiBeast "+icon("chevron")+"</a></section>"+
 "<section class='card about'><h3>Workout Timer Pro <em>by FlexiBeast</em></h3><details open><summary>What’s new · 1.01</summary><p>Editable timer dial, saved quick times by timer type (including full interval-workout settings), 15-second controls, larger interval settings, automatic landscape display and louder voice announcements after the audible cue. Voice coaching is enabled by default for new users.</p></details><details><summary>Privacy &amp; cookie preferences</summary><p>Workouts, history and preferences stay in this browser. Shared links include the workout details you choose to send. The website works without an account. Hosting providers may process ordinary connection and security logs.</p><p>This web app uses local storage and an offline cache. It sets no tracking or advertising cookies, so there are no optional cookies to enable or disable. Your browser controls site data and cookie preferences. Export a backup before clearing site data.</p></details></section></div></div>";
}
function render(){
 document.documentElement.dataset.view=state.view;applyTheme();navActive();
 const screen={home:renderHome,timers:renderTimers,workouts:renderWorkouts,builder:renderBuilder,stats:renderStats,coach:renderCoach,settings:renderSettings}[state.view];
 $("#view").innerHTML=screen?screen():"";
 if(session){$$("[id^='cfg-'],#basic-min,#basic-sec,[data-action='basic-direction']").forEach(e=>e.disabled=true)}
 renderMini();
 if(state.focus)renderFocus();
 if(session)updateTimerElements();
 updateLandscape();
}
function dialog(title,body,footer=""){
 const root=$("#dialog-root");
 root.innerHTML="<div class='modal-backdrop' data-action='backdrop'><div class='modal' tabindex='-1' role='dialog' aria-modal='true' aria-labelledby='modal-title'><div class='modal-header'><h2 id='modal-title'>"+esc(title)+"</h2><button class='icon-btn' aria-label='Close dialog' data-action='close-dialog'>"+icon("close")+"</button></div>"+body+"<div class='modal-footer'>"+footer+"</div></div></div>";
 $(".modal").focus?.();
}
function closeDialog(){timeEdit=null;const root=$("#dialog-root");if(root)root.innerHTML=""}
function confirmAction(title,text,confirm,action,id=""){
 dialog(title,"<p class='muted-note'>"+esc(text)+"</p>","<button class='btn btn-secondary' data-action='close-dialog'>Cancel</button><button class='btn btn-primary' data-action='"+action+"' "+(id?attrs("id",id):"")+">"+esc(confirm)+"</button>");
}


// Audio cues are synthesised locally and require an explicit user interaction in browsers.
function audio(){
 try{
  const AC=window.AudioContext||window.webkitAudioContext;
  if(!AC)return null;
  if(!audioCtx)audioCtx=new AC();
  if(audioCtx.state==="suspended")audioCtx.resume().catch(()=>{});
  return audioCtx;
 }catch{return null}
}
// Track actual oscillator completion events, not an estimated cue length.
const activeCueSounds=new Set();
let coachGeneration=0;
function cancelCoach(){
 coachGeneration++;
 try{window.speechSynthesis?.cancel()}catch{}
 return coachGeneration;
}
function note(ctx,frequency,start,duration,volume,style="camp"){
 return new Promise(resolve=>{
  try{
   const g=ctx.createGain(),osc=ctx.createOscillator(),osc2=ctx.createOscillator();
   const filter=ctx.createBiquadFilter();
   filter.type="lowpass";filter.frequency.value=style==="camp"?1450:2500;
   osc.type=style==="camp"?"sawtooth":style==="beep"?"sine":"triangle";
   osc2.type=style==="camp"?"triangle":"sine";
   osc.frequency.setValueAtTime(frequency,start);
   osc2.frequency.setValueAtTime(frequency*(style==="camp"?1.004:2),start);
   g.gain.setValueAtTime(.0001,start);
   g.gain.linearRampToValueAtTime(volume,start+.04);
   g.gain.setValueAtTime(volume*.72,start+Math.max(.05,duration-.18));
   g.gain.exponentialRampToValueAtTime(.0001,start+duration);
   osc.connect(filter);osc2.connect(filter);filter.connect(g);g.connect(ctx.destination);
   // Both oscillators stop at exactly the same scheduled time.
   osc2.onended=()=>{try{g.disconnect();filter.disconnect()}catch{}resolve()};
   osc.start(start);osc2.start(start);
   osc.stop(start+duration+.03);osc2.stop(start+duration+.03);
  }catch{resolve()}
 });
}
function playSound(kind="work",force=false){
 if(!force&&!data.settings.sound)return Promise.resolve();
 // For exceptionally short intervals, do not mask the spoken coach with a countdown tick.
 if(kind==="tick"&&window.speechSynthesis?.speaking)return Promise.resolve();
 const ctx=audio();if(!ctx)return Promise.resolve();
 const t=ctx.currentTime+.04,style=data.settings.soundTheme,vol=data.settings.volume/100;
 if(vol<=0)return Promise.resolve();
 const notes=[],add=(...args)=>notes.push(note(ctx,...args));
 if(kind==="tick"){add(770,t,.10,.13*vol,"beep")}
 else if(kind==="finish"){
  add(392,t,.72,.17*vol,style);
  add(493.88,t+.30,.80,.17*vol,style);
  add(587.33,t+.65,1.35,.20*vol,style);
  add(784,t+.65,1.35,.09*vol,style);
 }else if(style==="camp"){
  const base=kind==="rest"||kind==="setrest"?349.23:392;
  add(base,t,1.4,.19*vol,"camp");
  add(base*1.25,t+.11,1.29,.12*vol,"camp");
  add(base*1.5,t+.26,1.14,.075*vol,"camp");
 }else if(style==="chime"){
  add(kind==="rest"?523.25:783.99,t,.85,.15*vol,"chime");
  add(kind==="rest"?659.26:987.77,t+.13,.7,.12*vol,"chime");
 }else{
  add(kind==="rest"?480:700,t,.27,.20*vol,"beep");
  add(kind==="rest"?480:700,t+.33,.27,.20*vol,"beep");
 }
 // Oscillator completion precedes playback through the physical output buffer.
 // Allow a small tail and the browser-reported device latency before speaking.
 const latency=Number(ctx.baseLatency||0)+Number(ctx.outputLatency||0);
 const tailMs=Math.max(60,Math.min(500,Math.ceil(latency*1000)+40));
 const done=Promise.all(notes).then(()=>new Promise(resolve=>setTimeout(resolve,tailMs)));
 activeCueSounds.add(done);done.then(()=>activeCueSounds.delete(done));
 return done;
}
function speakCoach(text,preview=false){
 if(!("speechSynthesis" in window)||!("SpeechSynthesisUtterance" in window)){if(preview)toast("Voice coach is unavailable in this browser.");return}
 try{
   window.speechSynthesis.cancel();
   const utter=new SpeechSynthesisUtterance(text);utter.rate=1.08;utter.pitch=1.05;
   // A 60% voice boost, capped at the device speech API's maximum.
   utter.volume=Math.min(1,(data.settings.volume/100)*1.6);
   if(preview)utter.onerror=()=>toast("Voice preview could not play. Try opening in Safari.");
   window.speechSynthesis.speak(utter);
 }catch{if(preview)toast("Voice preview could not play.")}
}
async function speakWhenQuiet(token,text,preview=false){
 // Wait for every audible cue which is still playing, including a countdown beep
 // that began while we were waiting. New transitions invalidate stale phrases.
 while(activeCueSounds.size){
  await Promise.all([...activeCueSounds]);
  if(token!==coachGeneration)return;
 }
 if(token!==coachGeneration||(!preview&&!data.settings.voice))return;
 speakCoach(text,preview);
}
function coachWords(kind){
 return kind==="finish"?"Workout complete. Great job!":kind==="rest"?"Rest":kind==="setrest"?"Set break":kind==="warmup"?"Warm up":kind==="cooldown"?"Cool down":"Work";
}
function haptic(){if(data.settings.haptics&&navigator.vibrate)try{navigator.vibrate([90,45,90])}catch{}}
function cue(kind,force=false){
 const token=cancelCoach();
 playSound(kind,force);
 if(!force){haptic();if(data.settings.voice)speakWhenQuiet(token,coachWords(kind))}
}
function previewVoice(){
 const token=cancelCoach();
 playSound("work",true);
 speakWhenQuiet(token,"Warm up. Work. Rest. Set break. Cool down. Workout complete. Great job!",true);
}
async function awake(){
 if(!data.settings.keepAwake||!navigator.wakeLock||!session?.running||document.hidden)return;
 try{wakeLock=await navigator.wakeLock.request("screen")}catch{}
}
function releaseWake(){if(wakeLock){try{wakeLock.release()}catch{}wakeLock=null}}
function closeClock(){if(clockInterval){clearInterval(clockInterval);clockInterval=null}releaseWake()}
function getElapsed(){return session?(session.running?(performance.now()-session.origin)/1000:session.elapsed):0}
function begin(workout=null){
 if(session){toast("Finish or reset the running timer first.");return}
 if(workout){
  const plan=compileWorkout(workout);
  session={mode:"workout",plan,running:true,origin:performance.now(),elapsed:0,lastIndex:0,lastSecond:Infinity,laps:[],recorded:false};
  state.tab=workout.type==="tabata"?"tabata":workout.type==="hiit"?"hiit":workout.type==="emom"?"emom":"custom";
  state.selected=normalizeWorkout(workout);
  cue(plan.segments[0]?.kind||"work");
 }else{
  session={mode:"basic",duration:state.basicDuration,direction:state.basicDirection,running:true,origin:performance.now(),elapsed:0,lastIndex:0,lastSecond:Infinity,laps:[],recorded:false};
  state.tab="basic";
  cue("work");
 }
 if(!clockInterval)clockInterval=setInterval(tick,100);
 awake();nav(state.view==="coach"?"coach":"timers");
}
function recordCompleted(){
 if(!session||session.recorded)return;
 session.recorded=true;
 const duration=session.mode==="basic"?Math.round(getElapsed()):Math.round(session.plan.total);
 const name=session.mode==="basic"?"Basic Timer":session.plan.workout.name;
 const type=session.mode==="basic"?"basic":session.plan.workout.type;
 data.history.unshift({id:String(Date.now())+"-"+Math.random().toString(36).slice(2,6),name,type,duration,endedAt:new Date().toISOString(),completed:true});
 data.history=data.history.slice(0,500);persist();
}
function finish(){
 if(!session)return;
 const old=session;state.focus=false;removeFocus();
 session.elapsed=session.mode==="basic"?Math.max(0,session.duration):session.plan.total;
 session.running=false;closeClock();recordCompleted();cue("finish");
 render();
 dialog("Workout complete!","<div style='text-align:center;padding:12px 0'><div style='font-size:52px;margin-bottom:12px'>🏆</div><h3 style='font-size:24px;margin:0'>Great work!</h3><p class='muted-note'>"+esc(old.mode==="basic"?"Basic Timer":old.plan.workout.name)+" · "+formatTime(old.mode==="basic"?old.duration:old.plan.total)+"</p><p class='muted-note'>This session has been added to your workout history.</p></div>","<button class='btn btn-secondary' data-action='close-dialog'>Close</button><button class='btn btn-primary' data-action='finish-reset'>Back to timers</button>");
}
function tick(){
 if(!session||!session.running)return;
 const elapsed=getElapsed();
 if(session.mode==="basic"){
  if(session.direction==="down"&&elapsed>=session.duration){finish();return}
  if(session.direction==="down")maybeCountdown(session.duration-elapsed);
 }else{
  if(elapsed>=session.plan.total){finish();return}
  const idx=segmentAt(session.plan.segments,elapsed);
  if(idx!==session.lastIndex){
   session.lastIndex=idx;session.lastSecond=Infinity;
   cue(session.plan.segments[idx].kind);
   if(state.view==="timers"&&!state.focus)render();
   else updateTimerElements();
   return;
  }
  const seg=session.plan.segments[idx];
  maybeCountdown(seg.end-elapsed);
 }
 updateTimerElements();
}
function maybeCountdown(remaining){
 const curr=Math.ceil(remaining);
 if(curr!==session.lastSecond){
  session.lastSecond=curr;
  if(data.settings.countdown&&curr<=3&&curr>=1)playSound("tick");
 }
}
function pause(){
 if(!session||!session.running)return;
 session.elapsed=getElapsed();session.running=false;cancelCoach();closeClock();render()
}
function resume(){
 if(!session||session.running)return;
 if(session.mode==="workout"&&session.elapsed>=session.plan.total){resetImmediate();return}
 if(session.mode==="basic"&&session.direction==="down"&&session.elapsed>=session.duration){resetImmediate();return}
 session.origin=performance.now()-session.elapsed*1000;session.running=true;
 if(!clockInterval)clockInterval=setInterval(tick,100);awake();render()
}
function resetImmediate(preserveCoach=false){if(!preserveCoach)cancelCoach();closeClock();session=null;state.focus=false;removeFocus();render()}
function resetAsked(){if(!session){render();return}confirmAction("Reset timer?","The current timer will be cleared. This unfinished session will not be recorded.","Reset timer","confirm-reset")}
function skip(){
 if(!session||session.mode!=="workout")return;
 const s=viewSnapshot(),seg=session.plan.segments[s.index];
 if(!seg)return;
 const nextElapsed=Math.max(getElapsed(),seg.end+.001);
 if(nextElapsed>=session.plan.total){finish();return}
 session.origin=performance.now()-nextElapsed*1000;
 if(!session.running)session.elapsed=nextElapsed;
 session.lastIndex=segmentAt(session.plan.segments,nextElapsed);
 session.lastSecond=Infinity;
 cue(session.plan.segments[session.lastIndex].kind);
 render()
}
function basicLap(){
 if(!session||session.mode!=="basic")return;
 const e=getElapsed();session.laps.push(e);
 toast("Lap "+session.laps.length+" · "+formatClock(e));render()
}
function finishBasic(){
 if(!session||session.mode!=="basic")return;
 session.elapsed=getElapsed();session.running=false;closeClock();recordCompleted();cue("finish");
 toast("Timer saved to your history.");resetImmediate(true)
}
function updateLandscape(){
 const el=$("#landscape-display");if(!el)return;
 const s=viewSnapshot(), basic=session?session.mode==="basic":state.tab==="basic";
 const up=basic&&(session?session.direction:state.basicDirection)==="up";
 const value=s?(up?Math.floor(s.elapsed):s.remaining):basic?(up?0:state.basicDuration):compileWorkout(state.selected).segments[0]?.seconds||0;
 const kind=s?.kind||"ready", phase=kind==="done"?"Complete":!session?"Ready":!session.running?"Paused":basic?"Running":({warmup:"Warm up",cooldown:"Cool down",setrest:"Set break"}[kind]||kind);
 el.className="landscape-display "+kind;
 el.dataset.show=String(state.view==="timers"||state.view==="coach"||!!session);
 el.dataset.kind=basic?"basic":"interval";
 $("#landscape-digits").textContent=formatClock(value);$("#landscape-digits").dataset.long=String(formatClock(value).length>5);
 $("#landscape-phase").textContent=phase;
 $("#landscape-round").textContent=basic?"":s?.round||`Round 1 of ${state.selected.rounds}`;
}
function updateTimerElements(){
 const s=viewSnapshot();if(!s)return;
 const value=session?.mode==="basic"&&session.direction==="up"?formatClock(Math.floor(s.elapsed)):formatClock(s.remaining);
 const text=id=>$("#"+id);
 const d=text("timer-digits");
 if(d&&d.textContent!==value){d.textContent=value;d.dataset.long=value.length>5}
 const elapsed=text("elapsed");if(elapsed)elapsed.textContent=formatClock(Math.floor(s.elapsed));
 const ring=text("ring-fill");if(ring)ring.style.strokeDashoffset=(659.73*(1-s.progress)).toFixed(2);
 const cd=text("coach-digits");if(cd)cd.textContent=value;
 const cr=text("coach-round");if(cr)cr.textContent=s.round;
 const currentPhase=({warmup:"Warm up",cooldown:"Cool down",setrest:"Set break",done:"Complete"}[s.kind]||s.kind).toUpperCase();
 const cp=text("coach-phase");if(cp)cp.textContent=currentPhase;
 const name=text("coach-name");if(name&&session.mode==="workout")name.textContent=s.kind==="work"&&s.label!=="Work"?s.label:session.plan.workout.name;
 const cn=text("coach-next");if(cn)cn.textContent=session.mode==="basic"?(s.done?"Finished":s.round):s.next?("Next · "+s.next+" · "+formatClock(s.nextSeconds)):"Finished";
 const coach=text("coach-display");if(coach)coach.className="coach-page "+s.kind;
 const ftime=text("focus-time");if(ftime)ftime.textContent=value;
 const fphase=text("focus-phase");if(fphase){fphase.textContent=currentPhase;$("#focus-layer").className="focus-overlay "+s.kind}
 const fround=text("focus-round");if(fround)fround.textContent=s.round;
 const miniTime=text("mini-time");if(miniTime)miniTime.textContent=value;
 updateLandscape();
}
function renderMini(){
 const el=$("#mini-player");if(!el)return;
 if(!session||state.view==="timers"||state.view==="coach"){el.hidden=true;return}
 const s=viewSnapshot();
 const time=session.mode==="basic"&&session.direction==="up"?formatClock(Math.floor(s.elapsed)):formatClock(s.remaining);
 el.hidden=false;el.innerHTML="<div><span>"+esc(session.mode==="basic"?"Basic timer":session.plan.workout.name)+"</span><strong id='mini-time'>"+time+"</strong></div><button class='btn btn-small' data-action='show-timer'>"+icon("clock")+" Open timer</button><button class='icon-btn' data-action='"+(session.running?"pause":"resume")+"' aria-label='"+(session.running?"Pause":"Resume")+"'>"+icon(session.running?"pause":"play")+"</button>";
}
function removeFocus(){clearTimeout(unlockTimer);const f=$("#focus-layer");if(f)f.remove()}
function renderFocus(){
 removeFocus();if(!session||!state.focus)return;
 const e=document.createElement("div");e.className="focus-overlay";e.id="focus-layer";
 const s=viewSnapshot();
 e.innerHTML="<div class='focus-phase' id='focus-phase'>"+esc(s.kind.toUpperCase())+"</div><div class='focus-time' id='focus-time'>"+formatClock(s.remaining)+"</div><div class='focus-round' id='focus-round'>"+esc(s.round)+"</div>"+
 "<button class='focus-unlock' id='focus-unlock' type='button'>Hold to unlock</button><p class='focus-help'>Press and hold for 1.2 seconds to exit focus mode.</p><div class='focus-progress'><div id='focus-progress'></div></div>";
 document.body.appendChild(e);
 const btn=$("#focus-unlock");btn.focus({preventScroll:true});
 const cancel=()=>{clearTimeout(unlockTimer);const p=$("#focus-progress");if(p){p.style.transition="none";p.style.width="0%"}};
 const unlock=()=>{state.focus=false;removeFocus();render();toast("Focus lock off")};
 btn.addEventListener("pointerdown",ev=>{ev.preventDefault();const p=$("#focus-progress");if(p){p.style.transition="width 1.2s linear";p.style.width="100%"}clearTimeout(unlockTimer);unlockTimer=setTimeout(unlock,1200)});
 for(const name of ["pointerup","pointercancel","pointerleave"])btn.addEventListener(name,cancel);
 btn.addEventListener("keydown",ev=>{if(ev.key==="Enter"||ev.key===" "){ev.preventDefault();if(ev.repeat)return;clearTimeout(unlockTimer);unlockTimer=setTimeout(unlock,1200)}});
 btn.addEventListener("keyup",cancel);
}
function saveWorkout(form){
 const obj=Object.fromEntries(new FormData(form).entries());
 const name=String(obj.name||"").trim();if(!name){toast("Please enter a workout name.");return}
 const exercises=String(obj.exercises||"").split(/\r?\n/).map(x=>x.trim()).filter(Boolean);
 const existing=state.builderEditId?data.custom.find(x=>x.id===state.builderEditId):null;
 const workout=normalizeWorkout({...obj,name,exercises,finalRest:!!obj.finalRest,id:existing?.id||newId(),type:existing?.type||"custom",favorite:existing?.favorite||false});
 if(!workout.work||workout.work<1){toast("Work duration must be at least one second.");return}
 if(existing)data.custom=data.custom.map(w=>w.id===workout.id?workout:w);
 else data.custom.unshift(workout);
 state.builder=null;state.builderEditId=null;persist();toast("Workout saved!");nav("workouts")
}
function updateBuilderPreview(form){
 const values=Object.fromEntries(new FormData(form).entries());
 const w=normalizeWorkout({...values,name:values.name||"My workout",finalRest:!!values.finalRest,exercises:String(values.exercises||"").split(/\r?\n/)});
 state.builder=w;
 const total=$("#builder-duration");if(total)total.textContent=formatTime(compileWorkout(w).total);
 const set=(id,value)=>{const e=$("#"+id);if(e)e.textContent=value};
 set("prev-warmup",formatTime(w.warmup));set("prev-work",w.rounds+" × "+formatTime(w.work));set("prev-rest",formatTime(w.rest));set("prev-sets",String(w.sets));set("prev-cooldown",formatTime(w.cooldown));
}
function openBuilder(id=null){
 const w=id?(state.view==="timers"&&id===state.selected.id?state.selected:byId(id)):null;
 state.builder=w?normalizeWorkout({...w,id:w.id}):normalizeWorkout({id:"my-"+Date.now(),name:"My interval workout",type:"custom",category:"Custom",work:40,rest:20,rounds:8,sets:1,setRest:60,warmup:120,cooldown:120});
 // Built-in templates are duplicated rather than edited in-place.
 state.builderEditId=w&&data.custom.some(x=>x.id===w.id)?w.id:null;
 if(!state.builderEditId)state.builder.id="my-"+Date.now();
 nav("builder")
}
async function shareWorkout(id){
 const w=byId(id);if(!w)return;
 const token=encodeWorkout(w),url=location.origin+location.pathname+"#w="+token;
 try{
  if(navigator.share){await navigator.share({title:w.name,text:"Train with me on Workout Timer Pro",url});return}
 }catch(e){if(e.name==="AbortError")return}
 try{await navigator.clipboard.writeText(url);toast("Workout link copied.");return}catch{}
 dialog("Share workout","<p class='muted-note'>Copy this link and send it to anyone. It contains this workout preset, not your personal training history.</p><textarea class='textarea' readonly id='share-link'>"+esc(url)+"</textarea>","<button class='btn btn-primary' data-action='close-dialog'>Done</button>")
}
function downloadBackup(){
 const body=JSON.stringify({version:1,exportedAt:new Date().toISOString(),settings:data.settings,quickTimes:data.quickTimes,custom:data.custom,favorites:data.favorites,history:data.history},null,2);
 const file=new Blob([body],{type:"application/json"});const url=URL.createObjectURL(file);
 const a=document.createElement("a");a.href=url;a.download="Workout-Timer-Pro-Backup.json";document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),2000);toast("Backup downloaded.")
}
function restoreBackup(text){
 const obj=JSON.parse(text);if(!obj||obj.version!==1||!Array.isArray(obj.custom)||!Array.isArray(obj.history))throw Error("Not a Workout Timer Pro backup");
 const custom=obj.custom.map(normalizeWorkout).filter(w=>w.id!=="custom");
 const history=obj.history.slice(0,500).filter(x=>x&&typeof x.name==="string"&&Number.isFinite(Number(x.duration))&&Number(x.duration)>=0&&Number(x.duration)<=86400).map(x=>({id:String(x.id||""),name:x.name.slice(0,65),type:String(x.type||"custom"),duration:Number(x.duration),endedAt:String(x.endedAt||""),completed:x.completed!==false}));
 data.custom=custom;data.history=history;data.quickTimes=normalizeTimes(obj.quickTimes);data.favorites=Array.isArray(obj.favorites)?obj.favorites.filter(x=>typeof x==="string"):[];
 data.settings={...DEFAULT_SETTINGS,...(obj.settings||{})};
 data.settings.volume=n(data.settings.volume,0,100,65);
 if(!["light","dark","system"].includes(data.settings.theme))data.settings.theme="light";
 if(!["camp","beep","chime"].includes(data.settings.soundTheme))data.settings.soundTheme="camp";
 persist();nav("settings");toast("Backup restored.")
}
function checkShared(){
 const hash=location.hash;
 if(!hash.startsWith("#w="))return;
 try{
  const w=decodeWorkout(hash.substring(3));state.imported=w;
  dialog("Add shared workout?","<p class='muted-note'>Someone shared this interval preset with you.</p><div class='preview-block'><strong>"+esc(w.name)+"</strong><span>"+esc(shortWork(w))+"</span></div>","<button class='btn btn-secondary' data-action='decline-share'>Not now</button><button class='btn btn-primary' data-action='accept-share'>Save to my workouts</button>");
 }catch{toast("This workout link is invalid.");routeState(null,"","#home")}
}
async function toggleFullscreen(){
 try{
  if(document.fullscreenElement)await document.exitFullscreen();
  else await document.documentElement.requestFullscreen();
 }catch{toast("Fullscreen is not supported by this browser.")}
}
function action(name,id){
 if(name==="dial"){window.scrollTo(0,0);return}
 if(name==="setup"){if(state.tab==="basic")openTimeEditor("basic");else $(".interval-boxes")?.scrollIntoView({block:"center"});return}
 if(name==="edit-circle"){if(!session)openTimeEditor(state.tab==="basic"?"basic":"work");return}
 if(name==="edit-interval"){if(!session){if(id==="rounds")openRoundsEditor();else openTimeEditor(id)}return}
 if(name==="time-choice"&&timeEdit){showTimeValue(Number(id));return}
 if(name==="time-step"&&timeEdit){showTimeValue(timeValue()+Number(id));return}
 if(name==="round-step"){const f=$("#rounds-value");if(f)f.value=n(Number(f.value)+Number(id),1,99,state.selected.rounds);return}
 if(name==="add-time"){openQuickEditor();return}
 if(name==="edit-time"){openQuickEditor(id);return}
 if(name==="save-current-quick"){
  if(session)return;
  if(state.tab==="basic")openQuickEditor("",state.basicDirection==="up"?{type:"stopwatch",name:"Stopwatch"}:{type:"basic",name:"",seconds:state.basicDuration});
  else {const w=state.selected,type=Object.hasOwn(QUICK_TYPES,w.type)&&!["basic","stopwatch"].includes(w.type)?w.type:"custom";openQuickEditor("",{type,name:w.name,workout:structuredClone(w)})}
  return;
 }
 if(name==="all-times"){openAllTimes();return}
 if(name==="delete-time"){confirmAction("Delete saved time?","This will remove this timer preset from your saved times.","Delete time","confirm-delete-time",id);return}
 if(name==="confirm-delete-time"){data.quickTimes=data.quickTimes.filter(x=>x.id!==id);persist();closeDialog();render();return}
 if(name==="choose-time"){
  if(session){toast("Reset your current session to change timers.");return}
  const t=data.quickTimes.find(x=>x.id===id);if(t){
   if(t.type==="basic"||t.type==="stopwatch"){if(t.type==="basic")state.basicDuration=t.seconds;state.basicDirection=t.type==="stopwatch"?"up":"down";state.tab="basic"}
   else {state.selected=normalizeWorkout(t.workout);state.tab=["tabata","hiit","emom"].includes(t.type)?t.type:"custom"}
   nav("timers")
  }return
 }
 if(name==="theme"){
  data.settings.theme=document.documentElement.classList.contains("dark-mode")?"light":"dark";
  persist();applyTheme();
  const theme=$("[data-setting=theme]");if(theme)theme.value=data.settings.theme;
  return;
 }
 if(name==="sound"){data.settings.sound=!data.settings.sound;persist();render();return}
 if(name==="adjust"&&!session){state.basicDuration=n(state.basicDuration+Number(id),1,36059,300);render();return}

 if(name==="quick-tabata"){begin(byId("tabata-classic"));return}
 if(name==="basic"){if(session){toast("Reset your current session to change timers.");return}state.tab="basic";nav("timers");return}
 if(name==="preset"||name==="open-workout"){if(session){toast("Reset your current session to switch workouts.");return}const w=byId(id);if(w){state.selected=normalizeWorkout(w);state.tab=w.type==="tabata"?"tabata":w.type==="hiit"?"hiit":w.type==="emom"?"emom":"custom";nav("timers")}return}
 if(name==="timer-tab"){window.scrollTo(0,0);if(session){toast("Reset your current timer to change format.");return}state.tab=id;if(id!=="basic"){const target={tabata:"tabata-classic",hiit:"hiit-burner",emom:"emom-strength",custom:"full-body-circuit"}[id];state.selected=normalizeWorkout(byId(target))}render();return}
 if(name==="new-workout"){openBuilder();return}
 if(name==="builder-from-selected"){openBuilder(state.selected.id);return}
 if(name==="edit-workout"){openBuilder(id);return}
 if(name==="cancel-builder"){state.builder=null;state.builderEditId=null;nav("workouts");return}
 if(name==="library-filter"){state.libraryFilter=id;render();return}
 if(name==="favorite"){if(isFavorite(id))data.favorites=data.favorites.filter(x=>x!==id);else data.favorites.push(id);persist();render();return}
 if(name==="share-workout"){shareWorkout(id);return}
 if(name==="delete-workout"){confirmAction("Delete this workout?","The saved workout will be removed. Previous workout history remains intact.","Delete workout","confirm-delete",id);return}
 if(name==="confirm-delete"){data.custom=data.custom.filter(x=>x.id!==id);data.favorites=data.favorites.filter(x=>x!==id);persist();closeDialog();render();toast("Workout deleted.");return}
 if(name==="basic-direction"){if(session){toast("Reset the timer before changing direction.");return}state.basicDirection=id;render();return}
 if(name==="start"){if(state.tab==="basic")begin();else begin(state.selected);return}
 if(name==="pause"){pause();return}
 if(name==="resume"){resume();return}
 if(name==="restart"){const copy=session?.mode==="workout"?session.plan.workout:null;resetImmediate();begin(copy);return}
 if(name==="reset-timer"){resetAsked();return}
 if(name==="confirm-reset"){closeDialog();resetImmediate();return}
 if(name==="finish-reset"){closeDialog();resetImmediate();return}
 if(name==="skip"){skip();return}
 if(name==="lap"){basicLap();return}
 if(name==="finish-basic"){finishBasic();return}
 if(name==="show-timer"){nav("timers");return}
 if(name==="focus-lock"){if(!session){toast("Start a workout first.");return}state.focus=true;renderFocus();return}
 if(name==="fullscreen"){toggleFullscreen();return}
 if(name==="test-sound"){cancelCoach();playSound("work",true);return}
 if(name==="test-voice"){if(session?.running){toast("Pause or reset the timer before testing the voice.");return}previewVoice();return}
 if(name==="stats"||name==="timers"||name==="coach"){nav(name);return}
 if(name==="close-dialog"){closeDialog();return}
 if(name==="backdrop"){return}
 if(name==="history-detail"){const x=data.history.find(h=>h.id===id);if(x)dialog("Workout summary","<p><strong>"+esc(x.name)+"</strong></p><p class='muted-note'>"+new Date(x.endedAt).toLocaleString()+"<br>Duration: "+formatTime(x.duration)+"<br>Status: "+(x.completed?"Completed":"Partial")+"</p>","<button class='btn btn-primary' data-action='close-dialog'>Done</button>");return}
 if(name==="export"){downloadBackup();return}
 if(name==="import"){$("#import-file")?.click();return}
 if(name==="decline-share"){state.imported=null;closeDialog();routeState(null,"","#home");return}
 if(name==="accept-share"){if(state.imported){const w=normalizeWorkout({...state.imported,id:"my-"+Date.now()});data.custom.unshift(w);state.imported=null;persist();closeDialog();routeState(null,"","#workouts");nav("workouts");toast("Shared workout saved.")}return}
}
document.addEventListener("click",event=>{
 const navButton=event.target.closest("[data-nav]");
 if(navButton){nav(navButton.getAttribute("data-nav"));return}
 const button=event.target.closest("[data-action]");if(!button)return;
 if(button.getAttribute("data-action")==="backdrop"){if(event.target===button)closeDialog();return}
 action(button.getAttribute("data-action"),button.getAttribute("data-id")||"");
});
document.addEventListener("change",event=>{
 const target=event.target;
 if(target.id==="quick-type"){changeQuickType(target.value);return}
 if(target.id?.startsWith("quick-")&&target.closest("#quick-fields")){updateQuickTotal();return}
 if(target.matches("[data-setting]")){
  const key=target.getAttribute("data-setting"),value=target.type==="checkbox"?target.checked:target.type==="range"?n(target.value,0,100,65):target.value;
  if(!Object.hasOwn(DEFAULT_SETTINGS,key))return;
  data.settings[key]=value;if(key==="voice"&&!value)cancelCoach();persist();
  if(key==="theme"||key==="largeType")applyTheme();
  else if(key==="volume")target.closest(".setting-row").querySelector("small").textContent=value+"% of app cue volume";
  else if(state.view==="timers"&&key==="sound")render();
  return;
 }
 if(target.id==="chosen-workout"){
  if(session)return;
  const w=byId(target.value);if(w){state.selected=normalizeWorkout(w);state.tab=["tabata","hiit","emom"].includes(w.type)?w.type:"custom";render()}
  return;
 }
 if(["basic-min","basic-sec"].includes(target.id)){
  if(session)return;
  const m=n($("#basic-min")?.value,0,600,5),s=n($("#basic-sec")?.value,0,59,0);
  state.basicDuration=Math.max(1,m*60+s);
  target.value=target.id==="basic-min"?m:state.basicDuration%60;
  $("#timer-digits").textContent=formatClock(state.basicDuration);
  $("#timer-digits").dataset.long=state.basicDuration>5999;
  rememberSetup();
  return;
 }
 if(target.id.startsWith("cfg-")){
  if(session)return;
  const key=target.id.substring(4);
  if(key==="finalrest"){state.selected=normalizeWorkout({...state.selected,finalRest:target.checked});render();return}
  if(["work","rest","rounds","sets"].includes(key)){
   const rules={work:[1,3600],rest:[0,3600],rounds:[1,99],sets:[1,20]};
   const range=rules[key];state.selected=normalizeWorkout({...state.selected,[key]:n(target.value,...range,state.selected[key])});
   target.value=state.selected[key];
   $("#config-total").textContent=formatTime(compileWorkout(state.selected).total);
   $("#timer-surface").outerHTML=timerUI();
   rememberSetup();
  }return;
 }
 if(target.id==="import-file"&&target.files?.[0]){
  const f=target.files[0];if(f.size>2_000_000){toast("Backup is too large.");return}
  f.text().then(content=>{try{restoreBackup(content)}catch{toast("That file is not a valid Workout Timer Pro backup.")}}).catch(()=>toast("Could not read backup."));target.value="";return
 }
});
document.addEventListener("input",event=>{
 if(event.target.matches("#time-minutes,#time-seconds,#rounds-value")){
  event.target.value=event.target.value.replace(/[^0-9]/g,"");
  if(timeEdit&&$("#time-preview"))$("#time-preview").textContent=formatClock(timeValue());
 }
 if(event.target.closest("#quick-fields"))updateQuickTotal();
 const form=event.target.closest("#builder-form");
 if(form)updateBuilderPreview(form)
});
document.addEventListener("submit",event=>{
 if(event.target.id==="builder-form"){event.preventDefault();saveWorkout(event.target)}
 if(event.target.id==="time-edit-form"){event.preventDefault();saveTimeEditor()}
 if(event.target.id==="rounds-edit-form"){event.preventDefault();if(!session){state.selected=normalizeWorkout({...state.selected,rounds:n($("#rounds-value").value,1,99,state.selected.rounds)});closeDialog();render()}}
});
document.addEventListener("keydown",event=>{
 if(state.focus||($("#dialog-root").firstChild&&event.key!=="Escape"))return; if(event.key==="Escape"){closeDialog();return}
 if(event.key===" "&&["timers","coach"].includes(state.view)&&!["INPUT","TEXTAREA","SELECT","BUTTON"].includes(document.activeElement?.tagName)){
  event.preventDefault();if(session){if(session.running)pause();else resume()}else if(state.tab==="basic")begin();else begin(state.selected)
 }
});
document.addEventListener("visibilitychange",()=>{
 if(!document.hidden&&session?.running){awake();tick()}
});
window.addEventListener("pagehide",releaseWake);
window.addEventListener("hashchange",()=>{if(location.hash.startsWith("#w="))checkShared()});
if(window.matchMedia){
 window.matchMedia("(prefers-color-scheme: dark)").addEventListener?.("change",()=>{if(data.settings.theme==="system")applyTheme()});
}

if("serviceWorker" in navigator&&location.protocol.startsWith("http"))window.addEventListener("load",()=>navigator.serviceWorker.register("./sw.js").catch(()=>{}));
if(location.hash&&/^#(home|timers|workouts|builder|stats|settings|coach)$/.test(location.hash)){
 state.view=location.hash.slice(1);
}
state.tab="tabata";
if(state.view==="timers"&&history.state?.tab){
 const setup=history.state;
 state.tab=["basic","tabata","hiit","emom","custom"].includes(setup.tab)?setup.tab:"tabata";
 state.selected=normalizeWorkout(setup.selected||presets[0]);
 state.basicDirection=setup.basicDirection==="up"?"up":"down";
 state.basicDuration=n(setup.basicDuration,1,36059,300);
}
render();checkShared();
