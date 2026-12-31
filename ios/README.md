# Workout Timer Pro by Flexibeast

Version 1.01 (build 3). Native SwiftUI iPhone project, iOS 17 or later. The app and its Live Activity use Apple frameworks. There are no package downloads, API keys, logins or server services. The website in the repository root can be developed separately.

## Open on a Mac

1. Download this branch from GitHub using Code → Download ZIP. Unzip and open `ios/WorkoutTimerPro.xcodeproj`.
2. Choose the WorkoutTimerPro scheme and an iPhone simulator, then press ⌘R. Allow Xcode to install the iOS simulator runtime if needed.
3. For a physical phone, add your Apple Account in Xcode Settings. In Signing & Capabilities select the same Team and automatic signing for both WorkoutTimerPro and WorkoutLive. The draft identifiers are `net.flyingmile.workouttimerpro` and `net.flyingmile.workouttimerpro.live`. If the first is unavailable, use your own identifier and keep the extension's .live suffix.
4. Connect the iPhone, trust the Mac, select the phone as the destination and follow Xcode's Developer Mode prompts. Press ⌘R.
5. In the app's Settings, enable Lock Screen alerts and grant permission. Live Activities must also be allowed on the device.

The in-app name is Workout Timer Pro by Flexibeast. Proposed App Store fields are “Workout Timer Pro” and “by Flexibeast”. No name reservation, signing identity or store record is included.

## Version 1.01 review

Build 3: Voice coach defaults to on, including a one-time migration from older settings; subsequent changes are retained. Audio-session setup and teardown run on a serial background queue, with playback awaiting activation. Lifecycle and timer updates are deferred out of SwiftUI's view transaction.

- Home shows outlined typed quick-time cards instead of the hero image. Add any timer type, edit via its pencil, or open All saved times. Existing saved workouts/history/settings are retained on upgrade. There is no fixed preset-count limit.
- On a timer, tap the dial or Set time for the numeric keyboard and 15/30/45/60-second choices. Tap Work, Rest or Rounds for direct editing; editing the configured interval plan is available before you start. Basic countdown adjustment buttons remain available during the timer.
- Rotate a phone during a timer for the full-width digits, phase and round, and rotate back for controls.
- Save the configured timer using Save quick time. Saved times are independent snapshots.
- Settings includes Discover FlexiBeast, cue volume and Test voice coach. Foreground voice plays after the actual alert completes, boosted up to the maximum speech volume. Very short phases may suppress an overlapping tick or stale announcement. System/Bluetooth volume still controls physical loudness.

## First workout

- Home → Tabata. Tap Work, Rest and Rounds to set 10 seconds, 5 seconds and 3 rounds. Final rest is on by default. Press Start.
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
