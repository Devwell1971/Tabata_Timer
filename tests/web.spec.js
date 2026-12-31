import {test,expect} from "@playwright/test";
const runtimeErrors=new WeakMap();
test.beforeEach(async({page})=>{
 const errors=[];page.on("pageerror",e=>errors.push(e.message));runtimeErrors.set(page,errors);
 await page.goto("/");
 await expect(page.getByRole("heading",{name:"My quick times"})).toBeVisible();
});
test.afterEach(async({page})=>{expect(runtimeErrors.get(page)||[]).toEqual([])});
async function setTimer(page,kind,minutes,seconds){
 const editor=kind==="basic" ? page.getByRole("button",{name:"Edit countdown time"}) : page.locator('[data-action="edit-interval"][data-id="'+kind+'"]');
 await editor.click();
 await expect(page.locator("#time-minutes")).toHaveAttribute("inputmode","numeric");
 await page.locator("#time-minutes").fill(minutes);
 await page.locator("#time-seconds").fill(seconds);
 await page.locator("#time-edit-form button[type=submit]").click();
}
test("home, tabs and coach display render without browser errors",async({page})=>{
 const errors=[];page.on("pageerror",e=>errors.push(e.message));
 await page.locator("[data-nav='timers']:visible").first().click();
 await expect(page.locator("#timer-digits")).toBeVisible();
 await page.locator("[data-nav='workouts']:visible").first().click();
 await expect(page.getByRole("heading",{name:"Workouts & presets"})).toBeVisible();
 await page.locator("[data-nav='stats']:visible").first().click();
 await expect(page.getByRole("heading",{name:"Every session adds up."})).toBeVisible();
 await page.locator("[data-nav='settings']:visible").first().click();
 await expect(page.getByRole("heading",{name:"Make it yours."})).toBeVisible();
 expect(errors).toEqual([]);
});
test("basic countdown finishes and is recorded in stats",async({page})=>{
 await page.locator("[data-nav='timers']:visible").first().click();
 await page.locator("[data-action='timer-tab'][data-id='basic']").click();
 await setTimer(page, "basic", "0", "1");
 await page.locator("#timer-primary").click();
 await expect(page.locator("#modal-title")).toContainText("Workout complete",{timeout:7000});
 await page.locator("[data-action='finish-reset']").click();
 await page.locator("[data-nav='stats']:visible").first().click();
 await expect(page.locator(".stat-large.blue b")).toHaveText("1");
});
test("Tabata timing transitions and finishes accurately",async({page})=>{
 await page.locator("[data-nav='timers']:visible").first().click();
 await setTimer(page, "work", "0", "1");
 await setTimer(page, "rest", "0", "1");
 await page.locator('[data-action="edit-interval"][data-id="rounds"]').click();
 await page.locator("#rounds-value").fill("2");
 await page.getByRole("button",{name:"Set rounds",exact:true}).click();
 await page.locator("#timer-primary").click();
 await expect(page.locator("#timer-phase")).toHaveText("WORK");
 await expect(page.locator("#timer-phase")).toHaveText("REST",{timeout:6000});
 await expect(page.locator("#modal-title")).toContainText("Workout complete",{timeout:9000});
});
test("create, favorite and persist a custom workout",async({page})=>{
 await page.locator("[data-nav='workouts']:visible").first().click();
 await page.locator("[data-action='new-workout']").first().click();
 await page.locator("#b-name").fill("Morning Energy");
 await page.locator("#work").fill("25");
 await page.locator("#rest").fill("15");
 await page.locator("#rounds").fill("5");
 await page.locator("#b-exercises").fill("Squats\nLunges");
 await page.locator("#builder-form button[type='submit']").click();
 await expect(page.locator(".workout-card h3",{hasText:"Morning Energy"})).toHaveCount(1);
 await page.locator(".workout-card",{hasText:"Morning Energy"}).locator("[data-action='favorite']").click();
 await page.reload();
 await page.locator("[data-nav='workouts']:visible").first().click();
 await page.locator("[data-action='library-filter'][data-id='favorites']").click();
 await expect(page.locator(".workout-card h3",{hasText:"Morning Energy"})).toBeVisible();
});
test("count-up timer pauses and resumes without drifting",async({page})=>{
 await page.locator("[data-nav='timers']:visible").first().click();
 await page.locator("[data-action='timer-tab'][data-id='basic']").click();
 await page.locator("[data-action='basic-direction'][data-id='up']").click();
 await page.locator("#timer-primary").click();
 await page.waitForTimeout(1250);
 await page.locator("#timer-primary").click();
 const held=await page.locator("#timer-digits").textContent();
 await page.waitForTimeout(1100);
 await expect(page.locator("#timer-digits")).toHaveText(held);
 await page.locator("#timer-primary").click();
 await page.waitForTimeout(1100);
 expect(await page.locator("#timer-digits").textContent()).not.toBe(held);
});
test("theme preferences survive reload",async({page})=>{
 await page.locator("[data-nav='settings']:visible").first().click();
 await page.locator("[data-setting='theme']").selectOption("dark");
 await expect(page.locator("html")).toHaveClass(/dark-mode/);
 await page.reload();
 await expect(page.locator("html")).toHaveClass(/dark-mode/);
});
test("mobile and desktop layouts avoid horizontal scrolling",async({page})=>{
 for(const view of ["home","timers","workouts","stats","settings"]){
  await page.locator("[data-nav='"+view+"']:visible").first().click();
  const x=await page.evaluate(()=>document.documentElement.scrollWidth-innerWidth);
  expect(x,view+" overflow").toBeLessThanOrEqual(1);
 }
 await page.setViewportSize({width:320,height:780});
 for(const view of ["home","timers","workouts","stats","settings"]){
  await page.locator("[data-nav='"+view+"']:visible").first().click();
  const overflow=await page.evaluate(()=>document.documentElement.scrollWidth-innerWidth);
  expect(overflow,view+" 320px overflow").toBeLessThanOrEqual(1);
 }
});
test("focus lock can be deliberately unlocked",async({page})=>{
 await page.locator("[data-action='quick-tabata']:visible").first().click();
 await page.locator("[data-action='focus-lock']").first().click();
 await expect(page.locator("#focus-layer")).toBeVisible();
 const btn=page.locator("#focus-unlock");
 const box=await btn.boundingBox();
 await page.mouse.move(box.x+box.width/2,box.y+box.height/2);
 await page.mouse.down();await page.waitForTimeout(1400);await page.mouse.up();
 await expect(page.locator("#focus-layer")).toHaveCount(0);
});

test("reset button is clearly labelled and reset requires confirmation",async({page})=>{
 await page.locator("[data-nav='timers']:visible").first().click();
 const reset=page.getByRole("button",{name:"Reset timer"});
 await expect(reset).toBeVisible();
 await expect(reset).toHaveCSS("min-height","48px");
 await page.locator("#timer-primary").click();
 await reset.click();
 await expect(page.locator("#modal-title")).toHaveText("Reset timer?");
 await page.getByRole("button",{name:"Cancel"}).click();
 await expect(page.locator("#timer-digits")).toBeVisible();
 await reset.click();
 await page.locator("[data-action='confirm-reset']").click();
 await expect(page.locator("#timer-phase")).toHaveText("READY");
});
test("coach display also shows labelled reset action",async({page})=>{
 await page.locator("[data-action='quick-tabata']:visible").first().click();
 await page.locator("[data-action='coach']:visible").first().click();
 const reset=page.getByRole("button",{name:"Reset timer"});
 await expect(reset).toBeVisible();
 await reset.click();
 await expect(page.locator("#modal-title")).toHaveText("Reset timer?");
});

test("branded home, quick adjustments and light/dark controls",async({page})=>{
 await expect(page).toHaveTitle(/Workout Timer Pro by FlexiBeast/);
 await page.getByRole("button",{name:"Use dark mode"}).click();
 await page.locator("[data-action='basic']").click();
 await setTimer(page,"basic","9","0");
 await page.locator('[data-action="adjust"][data-id="15"]').click();
 await page.locator('[data-action="adjust"][data-id="-15"]').click();
 await expect(page.locator("#timer-digits")).toHaveText("09:00");
 await page.locator('[data-action="sound"]').click();
 await expect(page.getByRole("checkbox",{name:"Sound",exact:true})).not.toBeChecked();
 await page.reload();
 await expect(page.locator("html")).toHaveClass(/dark-mode/);
 await expect(page.locator("#timer-digits")).toHaveText("09:00");
 await expect(page.getByRole("checkbox",{name:"Sound",exact:true})).not.toBeChecked();
 await page.getByRole("button",{name:"Back to home"}).click();
 await page.getByRole("button",{name:"Use light mode"}).click();
 await expect(page.locator("html")).not.toHaveClass(/dark-mode/);
});

test("existing data, system appearance and dark interval screens",async({page})=>{
 await page.evaluate(()=>localStorage.setItem("tempo-fit-web-v1",JSON.stringify({
  settings:{theme:"system",sound:false},custom:[{id:"my-old",name:"Hill sprints",work:15,rounds:4,rest:10}],
  history:[{id:"one",name:"Previous run",duration:120,endedAt:new Date().toISOString()}]
 })));
 await page.emulateMedia({colorScheme:"dark"});
 await page.reload();
 await expect(page.locator("html")).toHaveClass(/dark-mode/);
 await expect(page.getByText("Previous run")).toBeVisible();
 await page.locator('[data-nav="workouts"]:visible').first().click();
 await expect(page.getByText("Hill sprints")).toBeVisible();
 await page.locator('[data-nav="home"]:visible').first().click();
 await page.locator('[data-id="tabata-classic"]').click();
 await page.locator("#timer-primary").click();
 await page.locator('[data-action="skip"]').click();
 await expect(page.locator("#timer-phase")).toHaveText("REST");
 await page.locator('[data-action="skip"]').click();
 await expect(page.locator("#timer-round")).toHaveText("Round 2 of 8");
 await expect(page.locator("#progress-dots .filled")).toHaveCount(2);
 await page.emulateMedia({colorScheme:"light"});
 await expect(page.locator("html")).not.toHaveClass(/dark-mode/);
});

test("HIIT and EMOM tiles show the right first interval",async({page})=>{
 await page.locator('[data-id="hiit-burner"]').click();
 await expect(page.locator("#timer-digits")).toHaveText("02:00");
 await page.locator("#timer-primary").click();
 await expect(page.locator("#timer-phase")).toHaveText("WARM UP");
 await page.locator('[data-action="reset-timer"]').click();
 await page.locator('[data-action="confirm-reset"]').click();
 await page.getByRole("button",{name:"Back to home"}).click();
 await page.locator('[data-id="emom-strength"]').click();
 await expect(page.locator("#timer-digits")).toHaveText("00:45");
 await page.locator("#timer-primary").click();
 await expect(page.locator("#timer-title")).toHaveText("Squats");
});

test("cached home and timer work offline",async({page,context})=>{
 await page.evaluate(async()=>{await navigator.serviceWorker.ready});
 await context.setOffline(true);
 try{
  await page.reload();
  await page.locator("[data-action='basic']").click();
  await expect(page.locator("#timer-digits")).toHaveText("05:00");
 }finally{await context.setOffline(false)}
});



test("typed quick times persist full interval setup and load the correct timer",async({page})=>{
 await page.getByRole("button",{name:"Add time",exact:true}).click();
 await page.locator("#quick-type").selectOption("hiit");
 await page.locator("#time-name").fill("Morning HIIT");
 await page.locator("#quick-work").fill("35");
 await page.locator("#quick-rest").fill("15");
 await page.locator("#quick-rounds").fill("6");
 await page.locator("#quick-sets").fill("2");
 await page.locator(".quick-advanced summary").click();
 await page.locator("#quick-warmup").fill("60");
 await page.locator("#quick-cooldown").fill("30");
 await page.locator("#quick-setRest").fill("20");
 await page.locator("#quick-exercises").fill("Squats");
 await page.getByRole("button",{name:"Save time",exact:true}).click();
 await page.reload();
 await expect(page.getByRole("button",{name:"Load Morning HIIT"})).toBeVisible();
 await page.getByRole("button",{name:"Load Morning HIIT"}).click();
 await expect(page.getByRole("heading",{name:"HIIT",exact:true})).toBeVisible();
 await expect(page.locator("#timer-digits")).toHaveText("01:00");
 await expect(page.locator(".interval-box.work b")).toHaveText("00:35");
 await expect(page.locator(".interval-box.rest b")).toHaveText("00:15");
 await expect(page.locator(".interval-box.rounds b")).toHaveText("6");
 await expect(page.locator("#cfg-sets")).toHaveValue("2");
});

test("new users have voice enabled, release notes are published and explicit preference survives",async({page})=>{
 await page.locator("[data-nav='settings']:visible").first().click();
 const voice=page.getByRole("checkbox",{name:"Voice announcements"});
 await expect(voice).toBeChecked();
 await expect(page.getByText("What’s new · 1.01")).toBeVisible();
 await voice.uncheck();
 await page.reload();
 await expect(voice).not.toBeChecked();
});

test("landscape presents a large timer and portrait restores controls",async({page})=>{
 await page.locator("[data-action='basic']").click();
 await page.setViewportSize({width:844,height:390});
 await expect(page.locator("#landscape-display")).toBeVisible();
 await expect(page.locator("#landscape-digits")).toHaveText("05:00");
 await page.setViewportSize({width:390,height:844});
 await expect(page.locator("#landscape-display")).not.toBeVisible();
 await expect(page.locator("#timer-primary")).toBeVisible();
});
