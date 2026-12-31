# Workout Timer Pro by FlexiBeast — Web Edition

A responsive, self-contained workout timer web app inspired by a native iOS design concept. Built in plain HTML, CSS and JavaScript modules. No backend, build tools, React, ads or third-party JavaScript.

## Web release 1.01
- All timer types can save complete quick-time settings.
- Tap the dial to enter a duration; use precise 15-second adjustments.
- Larger interval controls and automatic landscape timer display.
- Voice coaching is louder and waits until the alert ends. Enabled by default for new users.
- Existing browser data and explicit preferences remain available. Free web edition; no Apple in-app purchases on the website.

## Working features
- Basic stopwatch / countdown timer with pause, resume, reset, lap recording and completion logging.
- Tabata, HIIT, EMOM, AMRAP, circuit, run/walk and adjustable interval presets.
- Custom workout builder: work, rest, rounds, sets, between-set breaks, warm-up, cool-down and exercise names.
- Saved workouts, favourites, duplication, editing, deletion, shareable preset links.
- Local workout history, completed sessions, streaks and weekly training chart.
- Audio options: long cheerful camp horn, clean beeps or softer chimes, optional voice coach, final three-second countdown, and vibration when supported.
- Coach display, fullscreen support, accidental-touch focus lock, screen wake lock when supported.
- Light/dark/system themes, large numerals, local data import/export.
- PWA installation and offline caching with service worker (served over HTTPS or localhost).

## Known platform limitations
This is a website, not yet a native iOS/Watch app. Apple Health/HealthKit, Watch companion, Dynamic Island, Live Activities and OS-guaranteed background audio are not implemented in this version. Browsers may suspend background timers or audio when the screen locks. Elapsed time is computed from a monotonic clock so time accuracy catches up when a suspended tab resumes, but cues skipped while asleep cannot be replayed reliably. Wake Lock may not be supported in your browser. Health data is never collected.

## Run
Open index.html in a browser with a local HTTP server, e.g. using Python: python3 -m http.server 8000 (then visit http://localhost:8000). Direct file:// opening can block JavaScript modules.

## Deploy
GitHub Pages is configured in .github/workflows/pages.yml. Push main and the site is deployed automatically when GitHub Pages Source is GitHub Actions.

## Test
Automated tests can use core.js directly (all timing/formatting and workout plan functions are pure). Browser smoke tests should cover setup, preset selection, saving a workout, timer running, pause/resume/skip, focus lock, stats persistence, sharing, theme, and mobile widths.
