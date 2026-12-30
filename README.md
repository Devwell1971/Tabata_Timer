# Tabata Workout Timer

A standalone static workout timer, with no Replit, database, build process, package manager or external service dependency.

Features: adjustable work (1–3600 sec), rest (0–3600 sec), rounds (1–99); Start, Pause, Resume, Reset; long cheerful brass-style horn on transitions, rising finish fanfare, sound test and mute; phone-friendly display; installable PWA with offline asset cache.

## Run locally
Open `index.html` in a browser. Sound requires a user click before playing, as required by modern browsers. For service worker and install support, use a local web server or HTTPS hosting.

## GitHub Pages
Create a new repository, upload all files (including `.github/workflows/pages.yml`), and push to `main`. Under Settings → Pages, set Source to **GitHub Actions**. The included workflow deploys the site automatically on pushes to `main`.

## Notes
The browser must remain active for reliably audible alerts, especially on phones with the screen locked. Browser background throttling or device mute may prevent sounds. The clock uses monotonic time to avoid drift while it is active.
