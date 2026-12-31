# Workout Timer Pro by Flexibeast

Native SwiftUI iPhone project, iOS 17 or later. The app and its Live Activity use Apple frameworks. There are no package downloads, API keys, logins or server services. The website in the repository root can be developed separately.

## Open on a Mac

1. Download this branch from GitHub using Code → Download ZIP. Unzip and open `ios/WorkoutTimerPro.xcodeproj`.
2. Choose the WorkoutTimerPro scheme and an iPhone simulator, then press ⌘R. Allow Xcode to install the iOS simulator runtime if needed.
3. For a physical phone, add your Apple Account in Xcode Settings. In Signing & Capabilities select the same Team and automatic signing for both WorkoutTimerPro and WorkoutLive. The draft identifiers are `net.flyingmile.workouttimerpro` and `net.flyingmile.workouttimerpro.live`. If the first is unavailable, use your own identifier and keep the extension's .live suffix.
4. Connect the iPhone, trust the Mac, select the phone as the destination and follow Xcode's Developer Mode prompts. Press ⌘R.
5. In the app's Settings, enable Lock Screen alerts and grant permission. Live Activities must also be allowed on the device.

The in-app name is Workout Timer Pro by Flexibeast. Proposed App Store fields are “Workout Timer Pro” and “by Flexibeast”. No name reservation, signing identity or store record is included.

## First workout

- Home → Tabata → Edit. Set 10 seconds of work, 5 seconds of rest, 3 rounds and final rest on. Apply changes and press Start.
- Expect 45 seconds in total. Pause partway through work. Resume, try Skip and then Reset. Reset should cancel alerts and restore the first work interval without adding a history entry.
- Start again and let the session finish. Check Stats for one entry, then repeat the workout from that entry.
- Create a plan from Custom intervals. Save as a favourite, quit, reopen offline and verify the plan is still present.

## Checks before TestFlight

Run these commands from the ios folder with Xcode selected as the active developer directory.

```sh
swiftc Shared/Engine.swift Tests/main.swift -o /tmp/workout-timer-check
/tmp/workout-timer-check
xcodebuild -project WorkoutTimerPro.xcodeproj -scheme WorkoutTimerPro -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

On a physical iPhone, check the following in both appearance modes.

- Run a countdown, change its duration and test the stopwatch with two laps. Confirm a paused timer stays paused across relaunch.
- Try all three sounds and the voice coach with music playing through the speaker and Bluetooth headphones. Verify mute, incoming calls and audio route changes.
- Run Tabata and lock the screen. Check music, notification timing and the Live Activity. Test again after revoking notification permissions and under Focus and silent mode.
- Check automatic screen sleep returns after finishing and no notification fires after a reset. Lock the controls and confirm timer buttons stay unavailable until unlocked.
- Use airplane mode. Verify workouts and history survive relaunch and check deletion in both lists.

## Behaviour and limits

- Saved plans, session state and history use an atomic JSON file in Application Support. The device's backup settings apply. No data sync, HealthKit, watchOS, payments or analytics in this build.
- Timing uses absolute deadlines so a suspended app can catch up. A manual system clock change can affect a running session. Skipped time is excluded from recorded training. EMOM uses 60-second rounds and Tabata includes the last rest by default.
- In the foreground the app mixes sound with music and can use speech and haptics. In the background it relies on time-triggered local notifications. iOS controls delivery and volume. The app schedules up to 59 upcoming changes and the finish, refreshing on return. Keep the timer visible for spoken cues and countdown beeps.
- The Lock Screen and Dynamic Island show total remaining or elapsed time. After a suspended workout finishes, reopen the app to finalise history and dismiss the Live Activity.
- The app has a local privacy explanation. Before App Store submission, add live support and privacy links, review privacy disclosures against the final build, check signing, verify the name and complete device testing.
