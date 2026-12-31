import {BUILT_INS,DEFAULT_SETTINGS,n,normalizeWorkout,compileWorkout,segmentAt,formatClock,formatTime,computeStats,encodeWorkout,decodeWorkout} from "./core.js";

const STORE="tempo-fit-web-v1";
const $=s=>document.querySelector(s);
const $$=s=>Array.from(document.querySelectorAll(s));
const icon=(name,cl="")=>"<svg class='"+cl+"' aria-hidden='true'><use href='#i-"+name+"'></use></svg>";
const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const attrs=(name,val)=>"data-"+name+"='"+esc(val)+"'";
const pill=(label,color="peach")=>"<span class='chip "+color+"'>"+icon(label)+"</span>";
const presets=BUILT_INS.map(x=>normalizeWorkout(x));
const defaults={settings:{...DEFAULT_SETTINGS},custom:[],favorites:["tabata-classic","hiit-burner"],history:[]};
function load(){
 try{
  const value=JSON.parse(localStorage.getItem(STORE)||"null");
  if(!value||typeof value!=="object")return structuredClone(defaults);
  const raw=value.settings&&typeof value.settings==="object"?value.settings:{};
  const settings={...DEFAULT_SETTINGS,...raw};
  settings.volume=n(settings.volume,0,100,65);
  if(!["light","dark","system"].includes(settings.theme))settings.theme="light";
  if(!["camp","beep","chime"].includes(settings.soundTheme))settings.soundTheme="camp";
  const custom=Array.isArray(value.custom)?value.custom.slice(0,100).map(normalizeWorkout).filter(x=>x.id!=="custom"):[];
  const history=Array.isArray(value.history)?value.history.slice(0,500).filter(x=>x&&typeof x.name==="string"&&Number.isFinite(Number(x.duration))&&Number(x.duration)>=0&&Number(x.duration)<=86400).map(x=>({id:String(x.id||""),name:x.name.slice(0,65),duration:Number(x.duration),endedAt:String(x.endedAt||""),completed:x.completed!==false,type:String(x.type||"custom")})):[];
  return {settings,custom,favorites:Array.isArray(value.favorites)?value.favorites.filter(x=>typeof x==="string").slice(0,150):[],history};
 }catch{return structuredClone(defaults)}
}
const data=load();
const state={view:"home",libraryFilter:"all",selected:normalizeWorkout(presets[0]),basicDuration:300,basicDirection:"down",builder:null,builderEditId:null,toastTimer:0,focus:false,mini:false,tab:"",imported:null};
let session=null,clockInterval=null,audioCtx=null,wakeLock=null,unlockTimer=0;
const titleFor={home:"Home",timers:"Timers",workouts:"Workouts",builder:"Workout builder",stats:"Insights",settings:"Settings",coach:"Coach display"};
const allWorkouts=()=>[...presets,...data.custom];
const byId=id=>allWorkouts().find(w=>w.id===id);
const isFavorite=id=>data.favorites.includes(id);
const persist=()=>{try{localStorage.setItem(STORE,JSON.stringify(data))}catch{toast("Browser storage unavailable; changes may not persist.")}};
function toast(msg){const e=$("#toast");if(!e)return;e.textContent=msg;e.hidden=false;clearTimeout(state.toastTimer);state.toastTimer=setTimeout(()=>{e.hidden=true},3500)}
function applyTheme(){const dark=data.settings.theme==="dark"||(data.settings.theme==="system"&&matchMedia("(prefers-color-scheme: dark)").matches);document.documentElement.classList.toggle("dark-mode",dark);document.documentElement.classList.toggle("large-text",!!data.settings.largeType)}
function nav(view){if(!titleFor[view])view="home";state.view=view;state.focus=false;closeDialog();history.replaceState(null,"","#"+view);render();window.scrollTo({top:0,behavior:"auto"})}
function header(eyebrow,title,subtitle,right=""){return "<div class='heading-row'><div><p class='eyebrow'>"+esc(eyebrow)+"</p><h1>"+esc(title)+"</h1>"+(subtitle?"<p class='lead'>"+esc(subtitle)+"</p>":"")+"</div>"+right+"</div>"}
function section(title,action="",actionName=""){return "<div class='section-title'><h2>"+esc(title)+"</h2>"+(action?"<button class='link' data-action='"+esc(actionName)+"'>"+esc(action)+" →</button>":"")+"</div>"}
function tile(title,subtitle,color,ic,action,id="",wide=false){return "<button class='quick-card"+(wide?" wide":"")+"' data-action='"+action+"' "+(id?attrs("id",id):"")+"><span class='quick-icon "+color+"'>"+icon(ic)+"</span><span><strong>"+esc(title)+"</strong><small style='display:block'>"+esc(subtitle)+"</small></span>"+icon("chevron","arrow")+"</button>"}
function numberField(label,name,value,min,max,unit="sec"){return "<div class='field'><label for='"+name+"'>"+esc(label)+"</label><input class='input' type='number' id='"+name+"' name='"+name+"' min='"+min+"' max='"+max+"' step='1' inputmode='numeric' value='"+esc(value)+"'><small class='input-help'>"+esc(unit)+"</small></div>"}
function choice(value,label,selected){return "<option value='"+esc(value)+"'"+(value===selected?" selected":"")+">"+esc(label)+"</option>"}
function toggle(name,title,sub,checked,setting=true){return "<div class='switch-row'><div><strong>"+esc(title)+"</strong>"+(sub?"<p>"+esc(sub)+"</p>":"")+"</div><label class='switch'><input type='checkbox' "+(setting?attrs("setting",name):attrs("local-toggle",name))+(checked?" checked":"")+" aria-label='"+esc(title)+"'><span></span></label></div>"}
function navActive(){ $$("[data-nav]").forEach(el=>{const active=el.getAttribute("data-nav")===state.view;el.classList.toggle("active",active);if(active)el.setAttribute("aria-current","page");else el.removeAttribute("aria-current")});const b=$("#breadcrumb");if(b)b.innerHTML="Your training space <span>/</span> "+esc(titleFor[state.view]||"Home")}
function shortWork(w){return formatTime(w.work)+" work · "+formatTime(w.rest)+" rest · "+w.rounds+" rounds"}
function latest(){return data.history.slice(0,3)}
function colorFor(type){return type==="hiit"?"peach":type==="tabata"?"red":type==="emom"?"blue":type==="circuit"?"purple":type==="runwalk"?"green":"peach"}
function iconFor(type){return type==="hiit"?"flame":type==="tabata"?"layers":type==="emom"?"clock":type==="runwalk"?"activity":type==="circuit"?"activity":type==="basic"?"clock":"settings"}
function renderHome(){
 const s=computeStats(data.history);
 let latestRows=latest().map(x=>"<button class='recent-workout' data-action='history-detail' "+attrs("id",x.id)+">"+pill(iconFor(x.type),colorFor(x.type))+"<span><strong>"+esc(x.name)+"</strong><small>"+new Date(x.endedAt).toLocaleDateString()+" · "+formatTime(x.duration)+"</small></span>"+icon("chevron","end-arrow")+"</button>").join("");
 if(!latestRows)latestRows="<div class='empty-state' style='padding:25px'><p>Your completed sessions will appear here.</p></div>";
 return header("YOUR TRAINING SPACE","Ready when you are.","Everything you need for a stronger session.")+
 "<div class='home-grid'><div class='home-left'>"+
 "<div class='hero'><div class='hero-copy'><p class='kicker'>YOUR TIME. YOUR TRAINING.</p><h2>Train with purpose.<br>Finish with pride.</h2><p>From a five-minute warm-up to your toughest interval session.</p><button class='hero-button' data-action='quick-tabata'>Start a classic Tabata →</button></div><div class='hero-art' aria-hidden='true'>20<small>/10</small></div></div>"+
 "<section>"+section("Quick start","All timers","timers")+"<div class='quick-grid'>"+
 tile("Basic Timer","Count up, down and log laps","peach","clock","basic")+
 tile("Tabata","20s work · 10s rest · 8 rounds","red","layers","preset","tabata-classic")+
 tile("HIIT","Powerful work / rest intervals","blue","flame","preset","hiit-burner")+
 tile("EMOM","Every minute on the minute","purple","clock","preset","emom-strength")+
 tile("Build your own","Create a workout that's exactly yours","green","settings","new-workout","",true)+
 "</div></section></div><div class='home-right'><section class='card daily-card'><div class='daily-top'><span class='daily-emoji'>"+icon("flame")+"</span><div><h3>Momentum matters</h3><p>Every session is progress.</p></div></div><div class='mini-stats'><div class='mini-stat'><b>"+s.streak+"</b><small>Day streak</small></div><div class='mini-stat'><b>"+s.sessions+"</b><small>Sessions completed</small></div><div class='mini-stat'><b>"+formatTime(s.totalSec)+"</b><small>Training time</small></div><div class='mini-stat'><b>"+data.custom.length+"</b><small>Custom workouts</small></div></div></section>"+
 "<section class='card' style='overflow:hidden'><div class='section-title' style='padding:19px 16px 6px;margin:0'><h3>Recent activity</h3><button class='link' data-action='stats'>See all →</button></div>"+latestRows+"</section>"+
 "<section class='card card-pad' style='background:linear-gradient(135deg,#fff7f2,#ffffff)'><div class='daily-top'>"+pill("heart","red")+"<div><h3>Make it yours</h3><p>Save and share your favourite intervals.</p></div></div><button style='margin-top:17px' class='btn btn-small btn-primary' data-action='new-workout'>Create a workout "+icon("plus")+"</button></section></div></div>";
}
function renderTabs(){
 return "<div class='pilltabs' role='group' aria-label='Timer type'>"+
 ["basic","tabata","hiit","emom","custom"].map(k=>"<button type='button' class='"+(state.tab===k?"active":"")+"' data-action='timer-tab' "+attrs("id",k)+">"+({basic:"Basic",tabata:"Tabata",hiit:"HIIT",emom:"EMOM",custom:"Custom"}[k])+"</button>").join("")+"</div>";
}
function svgRing(){return "<svg viewBox='0 0 240 240' aria-hidden='true'><circle class='ring-bg' cx='120' cy='120' r='105' fill='none'/><circle class='ring-fill' id='ring-fill' cx='120' cy='120' r='105' fill='none' stroke-dasharray='659.73' stroke-dashoffset='0'/></svg>"}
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
 return {index:idx,elapsed,remaining:done?0:Math.max(0,seg.end-elapsed),progress:done?0:Math.max(0,Math.min(1,(seg.end-elapsed)/seg.seconds)),label:done?"Well done!":seg.label,kind:done?"done":seg.kind,round:done?"Session complete":(seg.set?"Set "+seg.set+"/"+session.plan.workout.sets+" · Round "+seg.round+"/"+session.plan.workout.rounds:"Get ready"),next:next?next.label:"Finished",nextSeconds:next?next.seconds:0,done};
}
function timerUI(){
 const snap=viewSnapshot();
 const w=state.selected;
 const mode=session?session.mode:(state.tab==="basic"?"basic":"workout");
 const running=session&&(session.running||session.elapsed>0);
 const phase=snap?snap.kind:"ready";
 const label=snap?snap.label:(mode==="basic"?"Your timer":w.name);
 const remain=snap?snap.remaining:(mode==="basic"?state.basicDuration:w.work);
 const round=snap?snap.round:(mode==="basic"?"Count "+state.basicDirection:"Ready · "+w.rounds+" rounds");
 const next=snap?snap.next:(mode==="basic"?"":"Next: "+(w.rest?"Rest":"Finish"));
 const progress=snap?snap.progress:1;
 const offset=(659.73*(1-progress)).toFixed(2);
 const sub=mode==="basic"?"Flexible countdown or stopwatch":shortWork(w);
 const pauseIcon= session&&session.running?"pause":"play";
 const doPrimary=session?(snap?.done?"restart":session.running?"pause":"resume"):"start";
 let dots="";
 if(mode!=="basic"){const total=w.rounds;for(let i=0;i<Math.min(total,20);i++){const current=snap&&session?.mode==="workout"?session.plan.segments[Math.min(snap.index,session.plan.segments.length-1)]?.round||0:0;dots+="<span class='"+(current>i?"filled":"")+"'></span>"}}
 return "<div class='timer-surface card "+esc(phase)+"' id='timer-surface'>"+
 "<span class='timer-badge' id='timer-badge'>"+(phase==="ready"?"READY":phase.toUpperCase())+"</span>"+
 "<div class='timer-title' id='timer-title'>"+esc(label)+"</div><div class='timer-subtitle' id='timer-round'>"+esc(round)+"</div>"+
 "<div class='timer-ring'>"+svgRing()+"<div class='timer-ring-content'><div class='timer-count' id='timer-digits'>"+(mode==="basic"&&session?.direction==="up"?formatClock(snap.elapsed):formatClock(remain))+"</div><div class='phase-label' id='timer-phase'>"+(phase==="ready"?"READY":phase==="done"?"COMPLETE":phase==="setrest"?"SET BREAK":phase.toUpperCase())+"</div></div></div>"+
 "<div class='timer-controls'>"+
 "<button class='round-control primary' id='timer-primary' data-action='"+doPrimary+"' aria-label='"+(doPrimary==="start"?"Start":doPrimary==="restart"?"Start again":doPrimary==="pause"?"Pause":"Resume")+"'>"+icon(pauseIcon)+"</button>"+
 "<button class='round-control' data-action='"+(session?.mode==="basic"?"lap":"skip")+"' "+(!session?"disabled":"")+" aria-label='"+(session?.mode==="basic"?"Record lap":"Skip interval")+"' title='"+(session?.mode==="basic"?"Lap":"Skip")+"' >"+icon(session?.mode==="basic"?"flag":"skip")+"</button>"+
 "<button class='round-control' data-action='focus-lock' "+(!session?"disabled":"")+" title='Focus lock' aria-label='Lock controls'>"+icon("lock")+"</button></div>"+
 "<button type='button' class='timer-reset-button' data-action='reset-timer'>"+icon("reset")+" Reset timer</button>"+
 "<div class='timer-next'><span><span class='dot'></span><b>"+(mode==="basic"?"Elapsed time":"Up next")+"</b></span><span id='timer-next'>"+(mode==="basic"?formatClock(snap?snap.elapsed:0):esc(next||"Rest · "+formatClock(w.rest)))+"</span></div>"+
 (mode==="basic"?"<p class='muted-note' id='lap-text'>"+(session?.laps?.length?session.laps.length+" laps recorded":"Tap the flag to record a lap.")+(session?.mode==="basic"&&session.direction==="up"?" <button class=\'link-btn\' data-action=\'finish-basic\'>Finish &amp; save</button>":"")+"</p>":"<div class='round-dots' id='progress-dots' aria-hidden='true'>"+dots+"</div>")+
 "</div>";
}
function renderTimers(){
 if(!state.tab)state.tab="tabata";
 const basic=state.tab==="basic";
 const workout=state.selected;
 const stats=compileWorkout(workout);
 const locked=!!session;
 const status=locked?(viewSnapshot()?.done?"Completed":session.running?"Running":"Paused"):"";
 const right=basic?[
 "<div class='card config-card'><h3>Basic timer</h3><div class='field'><span class='field-label'>Timer direction</span><div class='pilltabs'><button data-action='basic-direction' data-id='down' class='"+(state.basicDirection==="down"?"active":"")+"'>Count down</button><button data-action='basic-direction' data-id='up' class='"+(state.basicDirection==="up"?"active":"")+"'>Count up</button></div></div>",
 "<div class='form-grid' style='margin-top:18px'>"+numberField("Minutes","basic-min",Math.floor(state.basicDuration/60),0,600,"minutes")+numberField("Seconds","basic-sec",state.basicDuration%60,0,59,"seconds")+"</div>",
 "<p class='muted-note'>Your timer works without needing a workout preset.</p></div>"
 ].join(""):[
 "<div class='card config-card'><div class='section-title'><h3>Workout setup</h3>"+(locked?"<span class='muted-note'>"+status+"</span>":"<button class='link' data-action='builder-from-selected'>Advanced →</button>")+"</div>",
 "<div class='field'><label for='chosen-workout'>Preset</label><select class='select' id='chosen-workout' "+(locked?"disabled":"")+">"+allWorkouts().map(x=>choice(x.id,x.name,x.id===workout.id)).join("")+"</select></div>",
 "<div class='form-grid' style='margin-top:17px'>",
 numberField("Work","cfg-work",workout.work,1,3600,"seconds"),
 numberField("Rest","cfg-rest",workout.rest,0,3600,"seconds"),
 numberField("Rounds","cfg-rounds",workout.rounds,1,99,"per set"),
 numberField("Sets","cfg-sets",workout.sets,1,20,"total"),
 "</div><label class='switch-row'><span><strong>Rest after final round</strong><p>"+(workout.type==="tabata"&&workout.work===20&&workout.rest===10&&workout.rounds===8&&workout.sets===1?"Classic Tabata takes four minutes.":"Include a rest after the last work interval.")+"</p></span><span class='switch'><input id='cfg-finalrest' type='checkbox' "+(workout.finalRest?"checked":"")+" "+(locked?"disabled":"")+"><span></span></span></label><div class='label-divider'></div><div class='switch-row'><strong>Total duration</strong><strong>"+formatTime(stats.total)+"</strong></div><p class='muted-note'>Optional warm-up, cooldown, set breaks and exercise labels are available in the workout builder.</p></div>"
 ].join("");
 const right2="<div class='card config-card'><h3>Audio & focus</h3>"+
 toggle("sound","Interval sounds","Long camp horn, chimes or beeps",data.settings.sound)+
 toggle("voice","Voice coach","Announce interval changes",data.settings.voice)+
 toggle("haptics","Vibration","When supported by your device",data.settings.haptics)+
 "<button class='btn btn-secondary' data-action='test-sound' style='width:100%;margin-top:18px'>"+icon("sound")+" Test sound</button></div>";
 return header("THE TIMER","Your time starts here.","Clean, powerful timing for every kind of workout.",
 "<button data-action='coach' class='btn btn-secondary btn-small'>"+icon("expand")+" Coach display</button>")+
 "<div style='margin-bottom:18px'>"+renderTabs()+"</div><div class='timer-layout'>"+timerUI()+"<aside class='timer-config'>"+right+right2+
 "<div class='inline-info'>"+icon("info")+" For reliable audible cues on mobile, keep this page open and your device awake. Background and locked-screen playback depends on the browser.</div></aside></div>";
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
 return header("YOUR WORKOUT LIBRARY","Workouts & presets","Start with a proven format, or create something entirely yours.",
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
 "<p class='muted-note' style='margin-top:14px'>No unnecessary rest is added after the final round. Set breaks only occur between sets.</p>"+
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
 toggle("voice","Voice announcements","Speak work, rest and finish",settings.voice)+
 toggle("countdown","Final three-second count","Short beeps before every change",settings.countdown)+
 toggle("haptics","Haptic feedback","Vibrate on compatible devices",settings.haptics)+
 toggle("keepAwake","Keep screen awake","Prevent sleep where browser supports it",settings.keepAwake)+
 "<button class='btn btn-secondary' data-action='test-sound' style='margin-top:18px'>"+icon("sound")+" Test selected sound</button></section>"+
 "<div class='grid'><section class='card'><h3>Appearance</h3><div class='setting-row'><div><strong>Theme</strong><small>Choose a light or dark display</small></div><select class='select' data-setting='theme'>"+choice("light","Light",settings.theme)+choice("dark","Dark",settings.theme)+choice("system","Follow system",settings.theme)+"</select></div>"+
 toggle("largeType","Larger timer numerals","Improve readability during exercise",settings.largeType)+"</section>"+
 "<section class='card'><h3>Your data</h3><p class='muted-note'>This web app works without an account. Your workouts and history are stored in this browser.</p><div class='builder-actions'><button class='btn btn-secondary' data-action='export'>"+icon("download")+" Export backup</button><button class='btn btn-secondary' data-action='import'>"+icon("layers")+" Import backup</button></div><input id='import-file' type='file' accept='application/json,.json' hidden></section>"+
 "<section class='inline-info accent-warning'><strong>Coming with the native Apple app</strong><br>Apple Watch, Apple Health/HealthKit, Live Activities, Dynamic Island and true lock-screen workout audio require native iOS development. This web version does not claim to provide them.</section></div></div>";
}
function render(){
 applyTheme();navActive();
 const screen={home:renderHome,timers:renderTimers,workouts:renderWorkouts,builder:renderBuilder,stats:renderStats,coach:renderCoach,settings:renderSettings}[state.view];
 $("#view").innerHTML=screen?screen():"";
 if(session){$$("[id^='cfg-'],#basic-min,#basic-sec,[data-action='basic-direction']").forEach(e=>e.disabled=true)}
 renderMini();
 if(state.focus)renderFocus();
 if(session)updateTimerElements();
}
function dialog(title,body,footer=""){
 const root=$("#dialog-root");
 root.innerHTML="<div class='modal-backdrop' data-action='backdrop'><div class='modal' role='dialog' aria-modal='true' aria-labelledby='modal-title'><div class='modal-header'><h2 id='modal-title'>"+esc(title)+"</h2><button class='icon-btn' aria-label='Close dialog' data-action='close-dialog'>"+icon("close")+"</button></div>"+body+"<div class='modal-footer'>"+footer+"</div></div></div>";
 $(".modal").focus?.();
}
function closeDialog(){const root=$("#dialog-root");if(root)root.innerHTML=""}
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
function note(ctx,frequency,start,duration,volume,style="camp"){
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
  osc.start(start);osc2.start(start);
  osc.stop(start+duration+.03);osc2.stop(start+duration+.03);
 }catch{}
}
function playSound(kind="work",force=false){
 if(!force&&!data.settings.sound)return;
 const ctx=audio();if(!ctx)return;
 const t=ctx.currentTime+.04,style=data.settings.soundTheme,vol=data.settings.volume/100;
 if(vol<=0)return;
 if(kind==="tick"){note(ctx,770,t,.10,.13*vol,"beep");return}
 if(kind==="finish"){
  note(ctx,392,t,.72,.17*vol,style);
  note(ctx,493.88,t+.30,.80,.17*vol,style);
  note(ctx,587.33,t+.65,1.35,.20*vol,style);
  note(ctx,784,t+.65,1.35,.09*vol,style);
 }else if(style==="camp"){
  const base=kind==="rest"||kind==="setrest"?349.23:392;
  note(ctx,base,t,1.4,.19*vol,"camp");
  note(ctx,base*1.25,t+.11,1.29,.12*vol,"camp");
  note(ctx,base*1.5,t+.26,1.14,.075*vol,"camp");
 }else if(style==="chime"){
  note(ctx,kind==="rest"?523.25:783.99,t,.85,.15*vol,"chime");
  note(ctx,kind==="rest"?659.26:987.77,t+.13,.7,.12*vol,"chime");
 }else{
  note(ctx,kind==="rest"?480:700,t,.27,.20*vol,"beep");
  note(ctx,kind==="rest"?480:700,t+.33,.27,.20*vol,"beep");
 }
}
function announce(kind){
 if(!data.settings.voice||!("speechSynthesis" in window))return;
 try{
  window.speechSynthesis.cancel();
  const spoken=kind==="finish"?"Workout complete. Great job!":kind==="rest"?"Rest":kind==="setrest"?"Set break":kind==="warmup"?"Warm up":kind==="cooldown"?"Cool down":"Work";
  const utter=new SpeechSynthesisUtterance(spoken);utter.rate=1.08;utter.pitch=1.05;utter.volume=data.settings.volume/100;
  window.speechSynthesis.speak(utter);
 }catch{}
}
function haptic(){if(data.settings.haptics&&navigator.vibrate)try{navigator.vibrate([90,45,90])}catch{}}
function cue(kind,force=false){
 playSound(kind,force);
 if(!force){haptic();announce(kind)}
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
 awake();state.view="timers";render();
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
 const old=session;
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
   render();return;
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
 session.elapsed=getElapsed();session.running=false;closeClock();render()
}
function resume(){
 if(!session||session.running)return;
 if(session.mode==="workout"&&session.elapsed>=session.plan.total){resetImmediate();return}
 if(session.mode==="basic"&&session.direction==="down"&&session.elapsed>=session.duration){resetImmediate();return}
 session.origin=performance.now()-session.elapsed*1000;session.running=true;
 if(!clockInterval)clockInterval=setInterval(tick,100);awake();render()
}
function resetImmediate(){closeClock();session=null;state.focus=false;removeFocus();render()}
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
 toast("Timer saved to your history.");resetImmediate()
}
function updateTimerElements(){
 const s=viewSnapshot();if(!s)return;
 const value=session?.mode==="basic"&&session.direction==="up"?formatClock(s.elapsed):formatClock(s.remaining);
 const text=id=>$("#"+id);
 const d=text("timer-digits");if(d)d.textContent=value;
 const ph=text("timer-phase");if(ph)ph.textContent=s.kind==="setrest"?"SET BREAK":s.kind==="done"?"COMPLETE":s.kind.toUpperCase();
 const badge=text("timer-badge");if(badge)badge.textContent=s.kind.toUpperCase();
 const ti=text("timer-title");if(ti)ti.textContent=s.label;
 const round=text("timer-round");if(round)round.textContent=s.round;
 const next=text("timer-next");if(next)next.textContent=session?.mode==="basic"?formatClock(s.elapsed):(s.next?(s.next+" · "+formatClock(s.nextSeconds)):"Finished");
 const ring=text("ring-fill");if(ring)ring.style.strokeDashoffset=(659.73*(1-s.progress)).toFixed(2);
 const surface=text("timer-surface");if(surface)surface.className="timer-surface card "+s.kind;
 const cd=text("coach-digits");if(cd)cd.textContent=value;
 const cr=text("coach-round");if(cr)cr.textContent=s.round;
 const cp=text("coach-phase");if(cp)cp.textContent=s.kind.toUpperCase();
 const cn=text("coach-next");if(cn)cn.textContent=s.next?("Next · "+s.next+" · "+formatClock(s.nextSeconds)):"Finished";
 const coach=text("coach-display");if(coach)coach.className="coach-page "+s.kind;
 const ftime=text("focus-time");if(ftime)ftime.textContent=value;
 const fphase=text("focus-phase");if(fphase)fphase.textContent=s.kind.toUpperCase();
 const fround=text("focus-round");if(fround)fround.textContent=s.round;
 const miniTime=text("mini-time");if(miniTime)miniTime.textContent=value;
}
function renderMini(){
 const el=$("#mini-player");if(!el)return;
 if(!session||state.view==="timers"||state.view==="coach"){el.hidden=true;return}
 const s=viewSnapshot();
 const time=session.mode==="basic"&&session.direction==="up"?formatClock(s.elapsed):formatClock(s.remaining);
 el.hidden=false;el.innerHTML="<div><span>"+esc(session.mode==="basic"?"Basic timer":session.plan.workout.name)+"</span><strong id='mini-time'>"+time+"</strong></div><button class='btn btn-small' data-action='show-timer'>"+icon("clock")+" Open timer</button><button class='icon-btn' data-action='"+(session.running?"pause":"resume")+"' aria-label='"+(session.running?"Pause":"Resume")+"'>"+icon(session.running?"pause":"play")+"</button>";
}
function removeFocus(){const f=$("#focus-layer");if(f)f.remove()}
function renderFocus(){
 removeFocus();if(!session||!state.focus)return;
 const e=document.createElement("div");e.className="focus-overlay";e.id="focus-layer";
 const s=viewSnapshot();
 e.innerHTML="<div class='focus-phase' id='focus-phase'>"+esc(s.kind.toUpperCase())+"</div><div class='focus-time' id='focus-time'>"+formatClock(s.remaining)+"</div><div class='focus-round' id='focus-round'>"+esc(s.round)+"</div>"+
 "<button class='focus-unlock' id='focus-unlock' type='button'>Hold to unlock</button><p class='focus-help'>Press and hold for 1.2 seconds to exit focus mode.</p><div class='focus-progress'><div id='focus-progress'></div></div>";
 document.body.appendChild(e);
 const btn=$("#focus-unlock");
 const cancel=()=>{clearTimeout(unlockTimer);const p=$("#focus-progress");if(p){p.style.transition="none";p.style.width="0%"}};
 const unlock=()=>{state.focus=false;removeFocus();toast("Focus lock off")};
 btn.addEventListener("pointerdown",ev=>{ev.preventDefault();const p=$("#focus-progress");if(p){p.style.transition="width 1.2s linear";p.style.width="100%"}clearTimeout(unlockTimer);unlockTimer=setTimeout(unlock,1200)});
 for(const name of ["pointerup","pointercancel","pointerleave"])btn.addEventListener(name,cancel);
 btn.addEventListener("keydown",ev=>{if(ev.key==="Enter"||ev.key===" "){ev.preventDefault();clearTimeout(unlockTimer);unlockTimer=setTimeout(unlock,1200)}});
 btn.addEventListener("keyup",cancel);
}
function saveWorkout(form){
 const obj=Object.fromEntries(new FormData(form).entries());
 const name=String(obj.name||"").trim();if(!name){toast("Please enter a workout name.");return}
 const exercises=String(obj.exercises||"").split(/\r?\n/).map(x=>x.trim()).filter(Boolean);
 const existing=state.builderEditId?data.custom.find(x=>x.id===state.builderEditId):null;
 const workout=normalizeWorkout({...obj,name,exercises,finalRest:!!obj.finalRest,id:existing?.id||"my-"+Date.now(),type:existing?.type||"custom",favorite:existing?.favorite||false});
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
 const w=id?byId(id):null;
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
  if(navigator.share){await navigator.share({title:w.name,text:"Train with me on Tempo Fit",url});return}
 }catch(e){if(e.name==="AbortError")return}
 try{await navigator.clipboard.writeText(url);toast("Workout link copied.");return}catch{}
 dialog("Share workout","<p class='muted-note'>Copy this link and send it to anyone. It contains this workout preset, not your personal training history.</p><textarea class='textarea' readonly id='share-link'>"+esc(url)+"</textarea>","<button class='btn btn-primary' data-action='close-dialog'>Done</button>")
}
function downloadBackup(){
 const body=JSON.stringify({version:1,exportedAt:new Date().toISOString(),settings:data.settings,custom:data.custom,favorites:data.favorites,history:data.history},null,2);
 const file=new Blob([body],{type:"application/json"});const url=URL.createObjectURL(file);
 const a=document.createElement("a");a.href=url;a.download="Tempo-Fit-Backup.json";document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),2000);toast("Backup downloaded.")
}
function restoreBackup(text){
 const obj=JSON.parse(text);if(!obj||obj.version!==1||!Array.isArray(obj.custom)||!Array.isArray(obj.history))throw Error("Not a Tempo Fit backup");
 const custom=obj.custom.slice(0,100).map(normalizeWorkout).filter(w=>w.id!=="custom");
 const history=obj.history.slice(0,500).filter(x=>x&&typeof x.name==="string"&&Number.isFinite(Number(x.duration))&&Number(x.duration)>=0&&Number(x.duration)<=86400).map(x=>({id:String(x.id||""),name:x.name.slice(0,65),type:String(x.type||"custom"),duration:Number(x.duration),endedAt:String(x.endedAt||""),completed:x.completed!==false}));
 data.custom=custom;data.history=history;data.favorites=Array.isArray(obj.favorites)?obj.favorites.filter(x=>typeof x==="string").slice(0,150):[];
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
 }catch{toast("This workout link is invalid.");history.replaceState(null,"","#home")}
}
async function toggleFullscreen(){
 try{
  if(document.fullscreenElement)await document.exitFullscreen();
  else await ($("#coach-display")||document.documentElement).requestFullscreen();
 }catch{toast("Fullscreen is not supported by this browser.")}
}
function action(name,id){
 if(name==="quick-tabata"){begin(byId("tabata-classic"));return}
 if(name==="basic"){if(session){toast("Reset your current session to change timers.");return}state.tab="basic";nav("timers");return}
 if(name==="preset"||name==="open-workout"){if(session){toast("Reset your current session to switch workouts.");return}const w=byId(id);if(w){state.selected=normalizeWorkout(w);state.tab=w.type==="tabata"?"tabata":w.type==="hiit"?"hiit":w.type==="emom"?"emom":"custom";nav("timers")}return}
 if(name==="timer-tab"){if(session){toast("Reset your current timer to change format.");return}state.tab=id;if(id!=="basic"){const target={tabata:"tabata-classic",hiit:"hiit-burner",emom:"emom-strength",custom:"full-body-circuit"}[id];state.selected=normalizeWorkout(byId(target))}render();return}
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
 if(name==="test-sound"){playSound("work",true);return}
 if(name==="stats"||name==="timers"||name==="coach"){nav(name);return}
 if(name==="close-dialog"){closeDialog();return}
 if(name==="backdrop"){return}
 if(name==="history-detail"){const x=data.history.find(h=>h.id===id);if(x)dialog("Workout summary","<p><strong>"+esc(x.name)+"</strong></p><p class='muted-note'>"+new Date(x.endedAt).toLocaleString()+"<br>Duration: "+formatTime(x.duration)+"<br>Status: "+(x.completed?"Completed":"Partial")+"</p>","<button class='btn btn-primary' data-action='close-dialog'>Done</button>");return}
 if(name==="export"){downloadBackup();return}
 if(name==="import"){$("#import-file")?.click();return}
 if(name==="decline-share"){state.imported=null;closeDialog();history.replaceState(null,"","#home");return}
 if(name==="accept-share"){if(state.imported){const w=normalizeWorkout({...state.imported,id:"my-"+Date.now()});data.custom.unshift(w);state.imported=null;persist();closeDialog();history.replaceState(null,"","#workouts");nav("workouts");toast("Shared workout saved.")}return}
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
 if(target.matches("[data-setting]")){
  const key=target.getAttribute("data-setting"),value=target.type==="checkbox"?target.checked:target.type==="range"?n(target.value,0,100,65):target.value;
  if(!Object.hasOwn(DEFAULT_SETTINGS,key))return;
  data.settings[key]=value;persist();render();return;
 }
 if(target.id==="chosen-workout"){
  if(session)return;
  const w=byId(target.value);if(w){state.selected=normalizeWorkout(w);render()}
  return;
 }
 if(["basic-min","basic-sec"].includes(target.id)){
  if(session)return;
  const m=n($("#basic-min")?.value,0,600,5),s=n($("#basic-sec")?.value,0,59,0);
  state.basicDuration=Math.max(1,m*60+s);render();return;
 }
 if(target.id.startsWith("cfg-")){
  if(session)return;
  const key=target.id.substring(4);
  if(key==="finalrest"){state.selected=normalizeWorkout({...state.selected,finalRest:target.checked});render();return}
  if(["work","rest","rounds","sets"].includes(key)){
   const rules={work:[1,3600],rest:[0,3600],rounds:[1,99],sets:[1,20]};
   const range=rules[key];state.selected=normalizeWorkout({...state.selected,[key]:n(target.value,...range,state.selected[key])});
   render();
  }return;
 }
 if(target.id==="import-file"&&target.files?.[0]){
  const f=target.files[0];if(f.size>2_000_000){toast("Backup is too large.");return}
  f.text().then(content=>{try{restoreBackup(content)}catch{toast("That file is not a valid Tempo Fit backup.")}}).catch(()=>toast("Could not read backup."));target.value="";return
 }
});
document.addEventListener("input",event=>{
 const form=event.target.closest("#builder-form");
 if(form)updateBuilderPreview(form)
});
document.addEventListener("submit",event=>{
 if(event.target.id==="builder-form"){event.preventDefault();saveWorkout(event.target)}
});
document.addEventListener("keydown",event=>{
 if(event.key==="Escape"){closeDialog();return}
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
render();checkShared();
