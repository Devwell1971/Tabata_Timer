# Workout Timer Pro by Flexibeast

Version 1.04 (candidate build 12) for TestFlight preparation after build 11 is physically tested. Universal SwiftUI app for iPhone and iPad running iOS or iPadOS 17 and later. The app and its Live Activity use Apple frameworks. There are no package downloads, API keys, logins or server services. The native app and website are separate releases.

## Version 1.04 device support

Use Xcode 27.1 or later for the TestFlight archive. The iOS 27.1 SDK exposes the Duo region and arrangement APIs. An older toolchain can exercise fallback views but cannot verify the fold. The app still runs on iOS 17 and later.

- On a phone, rotate sideways for the large clock and upright for the controls. Home, saved times and timer controls adjust to available space.
- On an open Duo, the dial sits beside the controls in a wide enough window. The system arranges the dial above the controls when the fold is horizontal, or beside them for a vertical fold. A narrow split uses the single scrolling column.
- On iPad, enlarge the window for a larger dial and control panel. A narrow window stacks the timer and controls. One workout remains active as the window resizes. Multiple simultaneous workouts and cross-device sync are outside this update.
- The Live Activity, iOS and Watch app share version 1.04, build 12 and both device families. Settings includes the current release notes. The same StoreKit product, app IDs, local storage, ten-workout allowance and review milestones are retained.

## Candidate build 12: independent Apple Watch companion

**Release gate:** Do not merge or distribute this candidate until Welly has tested and signed off build 11. Build 12 is reserved provisionally; use the next unused build number across the iOS, Live Activity and Watch targets if App Store Connect already has build 12. Keep the marketing version 1.04 unless a later store version is needed.

- The native SwiftUI Watch target (watchOS 10 or later) is embedded in the existing iOS app and runs independently. It shares the same verified StoreKit Lifetime Pro non-consumable, not a separate purchase. The existing per-device ten-workout allowance and local Watch history/defaults remain independent of iPhone; no account, server, HealthKit, WatchConnectivity or analytics.
- Test the ring on the smallest and largest supported watches, including larger text and VoiceOver. Check all nine timer modes, exact Digital Crown / +/- input, final rest, sets and local settings on relaunch; test Tabata work/rest at six seconds and final long rest, stopwatch laps and early completion, skip/reset, background return and force quit.
- WatchOS may suspend the app on wrist-down. The same absolute elapsed-time engine maintains accurate state on reopening. Permit local notifications to receive wrist-down phase, readiness and completion alerts; delivery/sound/haptics are governed by OS settings, Focus and routing. At most 59 upcoming boundaries plus completion are queued; reopen to refresh. The app uses real foreground haptics and audio/voice; no silent audio, fitness-session or other background keep-alive. Check speaker/headphones and with phone switched off or out of range. Verify denied notification permission leaves the timer usable, and pause/reset removes stale alerts.
- Check a fresh Watch install with no companion on the paired phone, airplane mode/offline timing, device relaunch, independent App Store download where supported, StoreKit sandbox restore of the original Lifetime Pro, Pro unlock on both devices, cancel, pending, refund and no duplicate charge. Watch-only free trial use does not decrement the phone allowance.
- In Xcode select WorkoutTimerWatch and a watchOS simulator; run the Watch app directly, and then use the iOS scheme to build the embedded product. Run Tests/preflight.sh (requires Xcode with watchOS SDK installed) and verify both the iOS simulator app and Watch simulator app. Physical Watch QA is still required. Sign the iOS and Watch targets with the same Apple Developer Team; automatic signing may need to register the companion bundle ID. Archive the iOS scheme using Any iOS Device, verify the archive includes Watch/WorkoutTimerWatch.app and matching bundle versions, and select App Store Connect distribution (not TestFlight Internal Only if eventual review is intended). Upload only after build 11 sign-off; assign the existing TestFlight group once processed. Do not submit for App Review until the new build passes physical QA.

## Build 11: background workout alerts — physical device verification

- Fresh install: start a timed workout with Sound on; grant notification permission when asked. With existing installs, open Settings and turn on Background / Lock Screen alerts. If previously denied, enable Allow Notifications and Sounds in iOS Settings.
- Use a short 10-second work / 5-second rest, two-round Tabata. Confirm the horn, then spoken prompt, while the app is active. Open a sheet or switch orientation; the timer and cues should continue.
- Go to the iPhone Home Screen or another app, and separately lock the phone. Verify the chosen notification sound at rest, work and completion, with no duplicate cue on returning. Test with music and headphones; notification routing, volume and Focus are controlled by iOS.
- Pause and wait beyond the original deadline; expect no phase alert. Resume, verify the new deadline. Skip, adjust a Basic timer, reset and discard; verify superseded alerts do not fire. Check Sound off or volume zero, background alerts off, and notification permission denied.
- Reopen after completion; verify exactly one history entry and one trial completion. Stopwatch should not schedule phase notifications. Check long workouts with more than 60 boundaries; the existing limit still applies.
- No silent audio tricks or background audio entitlement. System notification sounds are not live voice coaching or countdown beeps. Physical iPhone/iPad testing and the signed Xcode archive are required before replacing the App Review build.

## Build 11: advance and final-rest voice prompts

- With Voice coach on, test 9- and 10-second rests before work: only the 10-second rest announces “Get ready to work” at six seconds remaining, without another horn or vibration. Repeat for a longer rest and between sets. No readiness cue in the final rest.
- Test 19- and 20-second final rests: only the 20-second rest announces “Workout Complete, Great Work” after the selected transition horn (or immediately with Sound off). The timer continues through the rest/cool-down, and completion still uses the normal horn and records the session once; the foreground voice does not congratulate twice.
- Check pause/resume before and after the six-second threshold, skip, reset, Voice off, zero volume, music mixing and no duplicate prompts. Voice prompts require the app to be active; system background notifications retain their existing behavior.

## Build 11: restore Lifetime Pro — physical device verification

- In TestFlight, buy the non-consumable Lifetime Pro in Apple's sandbox. Confirm the green Pro badge and unlimited workouts. Restore in Settings and on the upgrade screen using the same account: progress is visible, followed by confirmation; no purchase or charge is initiated by Restore.
- On another device or after reinstall (back up any local history first), use the same TestFlight sandbox account. Verify launch entitlement, explicit restore, paid badge, Settings lifetime status and the ability to start a workout with the free allowance exhausted.
- Use a different sandbox account with no purchase: expect a clear no-purchase message, no unlock and no change to the workout allowance. Cancel Apple authentication; retry independently. Try offline/sync error, an unavailable product price, repeated taps and returning from Apple's system authentication prompt. Verify no false success or failure and refund/revocation still removes access.
- TestFlight transactions are sandbox transactions, not production purchases. Do not clear a tester's purchase history merely to test restoration. Verify the same sandbox account and environment before diagnosing a device failure.

## TestFlight checks

1. Select Xcode 27.1 or later. From this ios directory run “bash Tests/preflight.sh” on a Mac. This checks the SDK and source, runs engine and layout tests, builds for Simulator and checks both generated property lists. It does not upload anything.
2. In Device Hub, use a small iPhone and a Max. Start a Tabata session, rotate, then return. Check the same phase and elapsed time. Verify the controls lock, stopwatch laps, voice and one Stats entry per finished workout. Try larger text, light and dark appearance.
3. On iPhone Duo, start on the closed display, open fully, fold horizontally, rotate the fold vertically, close and reopen. Repeat while paused and editing a quick time. Check the dial, controls, edit state and lock. Check for missed or duplicate alerts at a transition.
4. On iPad mini and a large iPad, test all orientations and resize alongside another app during work and rest. Verify no actions disappear in a short window. Check behaviour in the background and on return. Use a physical device to verify the Live Activity, audio and purchase restoration.
5. To upload internally, select the same development team for both targets. Select WorkoutTimerPro, Any iOS Device (arm64), then Product → Archive. Verify 1.04 (12) in Organizer. Choose Distribute App → App Store Connect and upload, without submitting for App Review. After Apple processing, assign the build to the intended TestFlight group and check any compliance prompts. Do not select TestFlight Internal Only, because this same tested binary may later be submitted for App Review.

## Open on a Mac

1. Unzip the prepared source package and open `ios/WorkoutTimerPro.xcodeproj`. Keep your existing project and signing settings backed up.
2. Choose the WorkoutTimerPro scheme and an iPhone or iPad simulator, then press ⌘R. Allow Xcode to install the iOS simulator runtime if needed.
3. For a physical phone, add your Apple Account in Xcode Settings. In Signing & Capabilities select the same Team and automatic signing for both WorkoutTimerPro and WorkoutLive. The existing identifiers are `net.flyingmile.workouttimerpro` and `net.flyingmile.workouttimerpro.live`. Keep both unchanged for the existing App Store app and its lifetime purchase.
4. Connect the iPhone, trust the Mac, select the phone as the destination and follow Xcode's Developer Mode prompts. Press ⌘R.
5. In the app's Settings, enable Lock Screen alerts and grant permission. Live Activities must also be allowed on the device.

The installed app label is WT; retain the existing App Store listing name and storefront keywords. Core Spotlight indexes only the public app landing page under the full name, with timer-related keywords. The device’s Search settings and ranking may affect results. Open the app once and test “Workout timer” and “Timer” on a physical iPhone, and verify App Store discovery separately. No store metadata or signing identity is changed by this source package.

## Version 1.03 — design review changes

- Build 8 adds Rate This App in Settings and StoreKit requests after the fifth and twenty-fifth completed workouts. Test the prompt from an Xcode development build. TestFlight suppresses it. The App Store link requires a publicly available listing.
- Build 7 corrects the Home badge interaction: GoPro opens the upgrade sheet, while the green Pro badge and Checking state are passive, non-button status indicators. A tap-time entitlement guard also prevents opening the upgrade sheet if lifetime access has just been verified. The original paid Settings status and Restore purchases controls remain unchanged.
- Build 6 incorporated the approved Design Revision 4: the compact GoPro / Pro indicator sits to the right of My quick times in the same heading row, with a minimum 44-point touch target for GoPro. The full Home content starts directly below the status area; the bottom tab bar remains fixed. The + Time control is below the saved cards on the left, opposite All saved times on the right. Verified ownership determines the Pro indicator; the free workout balance and lifetime offer remain in Settings and the GoPro upgrade sheet.
- Home has direct-access Run/walk and Circuit tiles and no product or Quick start heading.
- Numeric timer editing and basic saved quick times use matching signed +15/+30/+45/+60 and -15/-30/-45/-60 second adjustments. Numeric bounds and the direct number pad remain unchanged.
- All timer types share the same interval-option styling in their workout editors; Rest between sets replaces Set break without changing duration calculations. The quick-time name is visibly editable.
- Settings shows verified lifetime purchase status, introduces the parent app, and contains the new What’s new entry.
- Home Screen icon label is WT; full-name and timer discovery metadata are indexed locally using Core Spotlight. Existing App Store metadata, product ID and bundle identifiers remain unchanged.
- Before TestFlight, build both targets, test Dark and Light mode, test GoPro/Pro with sandbox purchase/restore/refund and check Search discovery on an actual phone. No live deployment has been made.

## Version 1.02 — ten-workout trial and Lifetime Pro

- All features are available for the first ten completed workouts. A timed workout saved early, reset, or discarded does not count. Saving a stopwatch session with recorded time counts as its completion. Only one allowance is used per completed session ID, including a workout finished while the app was suspended.
- Existing installations receive a fresh ten-workout allowance on upgrading; saved workouts, settings and prior history are unchanged. History deletion does not reset the allowance. A separate on-device Keychain record helps preserve it across reinstallations on the same device; the trial is not a cross-device account service.
- After the tenth completion, starting another workout requires Lifetime Pro. The purchase sheet is optional until then. Saving and browsing workouts, stats and settings remain available after the allowance is used. No automatic payment or subscription.
- Lifetime Pro is a StoreKit 2 non-consumable. The app uses Apple-verified current entitlements, observes transaction updates, supports pending/cancelled transactions and provides Restore purchases. It displays the StoreKit storefront price, not a hardcoded UK price.

### App Store Connect setup (required before a live purchase)

1. In App Store Connect, complete the Paid Apps Agreement and banking/tax details.
2. Open the Workout Timer Pro app record and create a **Non-Consumable** in-app purchase. Reference name and English display name: Lifetime Pro. Product ID: `net.flyingmile.workouttimerpro.lifetime`. Set the UK storefront price to £4.99 and review other storefront prices. Description: Unlock unlimited workouts permanently after your first ten free workouts. No subscription.
3. Add the purchase review information and an actual in-app purchase screenshot from a test device. Submit the first purchase with the app version when ready. Do not publish or submit before device testing.
4. Xcode local testing: use File → New → File → StoreKit Configuration File, create a non-consumable product using the exact product ID above, with the UK price £4.99. In Edit Scheme → Run → Options select that configuration only for local testing. TestFlight uses Apple's sandbox rather than the local configuration.
5. Test fresh installation (10 remaining); reset/discard/partial save (unchanged); 1st completion (9 left); tenth completion (0 left); next start (blocked); cancel/pending purchase (still blocked); verify purchase (unlimited); restore on a fresh device with the same sandbox Apple Account; revoke/refund a sandbox purchase and verify access is refreshed. Also check history deletion, paused or background completion, offline trial continuation, stopwatch finish and persistence after relaunch. To repeat a fresh trial in development, use a new/erased simulator.

This package contains source code. It does not include an Apple-signed archive. Do not release until signing, product configuration and iPhone sandbox tests are complete.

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

Run the optional source and metadata check from the ios folder (Python 3), then the native checks with Xcode selected as the active developer directory.

```sh
python3 Tests/check_release.py
swiftc Shared/Engine.swift Tests/main.swift -o /tmp/workout-timer-check
/tmp/workout-timer-check
xcodebuild -project WorkoutTimerPro.xcodeproj -scheme WorkoutTimerPro -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

On a physical iPhone, check the following in both appearance modes.

- Compare Home to the approved 1.03 Design Revision 4: heading and compact access badge on the same row, no extra top gap, + Time below cards at left, All saved times at right, Run/walk and Circuit visible and bottom tabs fixed. Confirm GoPro has an easy tap target, including on a smaller screen and with larger text. After a verified purchase, tap the green Pro badge repeatedly and verify it does nothing, including no upgrade sheet and no VoiceOver button action. The Checking indicator is also non-interactive while ownership is being verified.
- With no presets, use + Time and Save your first time; with at least three presets, add, edit, load and view all saved times. Check that named quick times still persist, including different timer types.
- In Apple’s sandbox, verify GoPro and the free balance before purchase, green Pro and Lifetime access purchased after a verified purchase, restore and revocation. Check no changes to the existing purchase product or trial consumption.

- Set Basic to 2:00 using Set time, close it and reopen it. Try +/-15 seconds before starting; close, reopen, finish, reset and relaunch the app to check the configured duration persists. Verify temporary adjustments during a running or paused countdown do not change its next default. Switch to Count up and back; check the countdown is restored. Repeat with different work/rest/rounds in Tabata, HIIT, EMOM, Run/walk, Circuit, Custom intervals and AMRAP (including sets, warm-up, cool-down and exercises where applicable). Confirm untouched types use factory defaults, saved/quick-time presets and repeat-history sessions retain independent settings, and a cancelled editor does not change defaults. Verify an upgrade from an older data file preserves the saved history, trial ledger, options and paused session.
- Run a countdown, change its duration and test the stopwatch with two laps. Confirm a paused timer stays paused across relaunch. Verify the Basic Timer shows WORK when running in portrait and landscape (and Ready/Paused where displayed).
- Try all three sounds and the voice coach with music playing through the speaker and Bluetooth headphones. Verify mute, incoming calls and audio route changes.
- Run Tabata and lock the screen. Check music, notification timing and the Live Activity. Test again after revoking notification permissions and under Focus and silent mode.
- Check automatic screen sleep returns after finishing and no notification fires after a reset. Lock the controls and confirm timer buttons stay unavailable until unlocked.
- Use airplane mode. Verify workouts and history survive relaunch and check deletion in both lists.

## Behaviour and limits

- Saved plans, session state and history use an atomic JSON file in Application Support. The device's backup settings apply. No data sync, HealthKit, watchOS or analytics in this build. StoreKit handles optional in-app purchases; no external payment processor is used.
- Timing uses absolute deadlines so a suspended app can catch up. A manual system clock change can affect a running session. Skipped time is excluded from recorded training. EMOM uses 60-second rounds and Tabata includes the last rest by default.
- In the foreground the app mixes sound with music and can use speech and haptics. In the background it relies on time-triggered local notifications. iOS controls delivery and volume. The app schedules up to 59 upcoming changes and the finish, refreshing on return. The app-owned ticker supplies spoken cues and countdown beeps anywhere in the active app. On the first timed workout with sound enabled, the app requests notification permission if not yet determined. Enable Background / Lock Screen alerts in Settings to receive the selected sound when locked or using another app. Voice and countdown beeps are foreground-only.
- The Lock Screen and Dynamic Island show total remaining or elapsed time. After a suspended workout finishes, reopen the app to finalise history and dismiss the Live Activity.
- The app has a local privacy explanation. Before App Store submission, add live support and privacy links, review privacy disclosures against the final build, check signing, verify the name and complete device testing.

