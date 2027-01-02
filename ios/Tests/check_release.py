"""Source and metadata regressions. Run with Python 3; not an iOS runtime test."""
from pathlib import Path
import json, plistlib, re, xml.etree.ElementTree as ET

ios = Path(__file__).resolve().parents[1]
main = (ios / "App/Main.swift").read_text()
library = (ios / "App/Library.swift").read_text()
timer = (ios / "App/TimerScreen.swift").read_text()
store = (ios / "App/Store.swift").read_text()
engine = (ios / "Shared/Engine.swift").read_text()
project = (ios / "WorkoutTimerPro.xcodeproj/project.pbxproj").read_text()

def section(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]

home = section(main, "struct Home: View", "struct WorkoutRow: View")
quick = section(library, "struct QuickTimesSection: View", "struct QuickTimeTile: View")
badge = section(main, "struct HomeAccessBadge: View", "struct LifetimeUpgradeView: View")
settings = section(library, "struct SettingsView: View", "\n// END-OF-FILE")
assert "QuickTimesSection(editor: $editor, width: content)" in home and "HomeAccessBadge()" not in home
assert ".padding(.top, 0)" in home and ".toolbar(.hidden, for: .navigationBar)" in home
assert "Quick start" not in home and "Workout Timer Pro" not in home
assert "[Kind.basic, .tabata, .hiit, .emom, .run, .circuit]" in home
assert 'kind == .run ? "Run/walk"' in home and "Custom intervals" in home
assert quick.index('Text("My quick times")') < quick.index("HomeAccessBadge()") < quick.index("if store.data.quickTimes.isEmpty")
assert quick.index("QuickTimeTile(workout: workout") < quick.index('Label("Time", systemImage: "plus")') < quick.index('Label("All saved times (')
assert 'Button { editor = .new() }' in quick
assert 'NavigationLink { QuickTimesList() }' in quick
assert 'QuickTimeEditor(request: request)' in home and 'store.open(workout)' in quick
assert 'store.isPro' in badge and 'store.entitlementChecked' in badge
assert 'Text("GoPro")' in badge and 'Text("Pro")' in badge
assert '.frame(minHeight: 24)' in badge and '.frame(minWidth: 44, minHeight: 44' in badge
assert ".background(" in badge and badge.index(".background(") < badge.index(".frame(minWidth: 44, minHeight: 44")
# The checking and paid states must not contain buttons, tap gestures, or upgrade actions.
checking, paid = badge.split("if !store.entitlementChecked {", 1)[1].split("} else if store.isPro {", 1)
paid, free = paid.split("} else {", 1)
free, shared_style = free.split("private func capsule", 1)
for passive in (checking, paid, shared_style):
    assert "Button {" not in passive and "openUpgrade()" not in passive and ".onTapGesture" not in passive
    assert ".accessibilityHint" not in passive
assert 'Text("Checking")' in checking and 'Text("Pro")' in paid
assert 'capsule(tint: .green)' in paid and '.accessibilityLabel("Pro, lifetime access purchased")' in paid
assert 'Button {' in free and 'Text("GoPro")' in free
assert "guard store.entitlementChecked, !store.isPro else { return }" in free
assert free.index("guard store.entitlementChecked") < free.index("store.openUpgrade()")
assert badge.count("store.openUpgrade()") == 1
assert "Only GoPro opens the upgrade screen" in settings

assert 'else if store.isPro' in settings and 'Lifetime access purchased' in settings
assert settings.index("Visit FlexiBeast") < settings.index("FlexiBeast is our parent app")
assert "Then pay once for lifetime unlimited workouts." in settings and "Then pay once for lifetime unlimited workouts." in main
assert "Restore purchases" in settings
assert 'Section("1.03 ·' in settings and 'with + Time and All saved times below the cards' in settings
assert 'net.flyingmile.workouttimerpro.lifetime' in store and 'StoreKit.Transaction.currentEntitlements' in store
assert 'case .verified(let transaction)' in store and 'transaction.revocationDate == nil' in store

# Restore is an explicit, verified, independent action on both access screens.
restore = section(store, "func restoreLifetime() async {", "func persist()")
refresh = section(store, "func refreshEntitlement() async {", "func loadLifetimeProduct()")
read_entitlement = section(store, "private func readLifetimeEntitlement()", "private func applyLifetimeEntitlement(")
apply_entitlement = section(store, "private func applyLifetimeEntitlement(", "func refreshEntitlement()")
assert store.count("AppStore.sync()") == 1
assert restore.index("restoringPurchases = true") < restore.index("entitlementGeneration += 1") < restore.index("try await AppStore.sync()")
assert restore.index("try await AppStore.sync()") < restore.index("let restored = await readLifetimeEntitlement()") < restore.index("applyLifetimeEntitlement(restored)")
assert "guard !restoringPurchases else" in refresh and "entitlementRefreshDeferred = true" in refresh
assert "guard generation == entitlementGeneration, !restoringPurchases" in refresh
assert "restoringPurchases = false" in restore and "purchaseBusy = false" in restore and "entitlementRefreshDeferred" in restore
assert "case .verified(let transaction)" in read_entitlement and "transaction.productType == .nonConsumable" in read_entitlement
assert "transaction.productID == Self.lifetimeProductID" in read_entitlement and "transaction.revocationDate == nil" in read_entitlement
assert "case .unverified" in read_entitlement and "isPro = result == .owned" in apply_entitlement
assert "case .owned:" in restore and "case .notFound:" in restore and "case .unverified:" in restore
assert "StoreKitError.userCancelled" in restore and "Apple could not synchronize purchases" in restore
assert "product.purchase()" not in restore and "loadLifetimeProduct()" not in restore and "completeUpgradeIfOwned()" not in restore
assert "restoreNotice = " in restore and "showingUpgrade = false" not in restore
assert "!self.restoringPurchases, self.restoreNotice == nil" in store
assert "store.openUpgrade(restore:" not in settings
assert 'Button("Restore purchases") { Task { await store.restoreLifetime() } }' in settings
assert 'ProgressView("Checking purchases with Apple…")' in settings and "if let notice = store.restoreNotice" in settings
upgrade = section(main, "struct LifetimeUpgradeView: View", "\n// END-OF-FILE")
assert 'Button("Restore purchases") { Task { await store.restoreLifetime() } }' in upgrade
assert "store.restoreNotice ?? store.purchaseNotice" in upgrade
assert 'let steps = [15, 30, 45, 60]' in timer and timer.index("row(sign: 1)") < timer.index("row(sign: -1)")
assert 'onAdjust(sign * seconds)' in timer
assert 'Text("Set time").font(.headline)' in timer
assert 'basic ? "Work" : (phase?.label ?? "Complete")' in section(timer, "private func landscape(", "private func presentation(")
assert 'basic ? (s.running ? "Work" : idle ? "Ready" : "Paused")' in section(timer, "private func dial(", "private func setup(")
assert '"Running"' not in timer
assert "The Basic Timer displays Work rather than Running when started." in section(settings, 'Section("1.04 ·', 'Section("1.03 ·')
# Persist only committed standard-timer settings, not named presets or active adjustments.
assert "store.open(store.standardWorkout(kind), standard: true)" in home
assert "Builder(workout: store.standardWorkout(.custom), standardTimer: true)" in home
assert "Builder(workout: store.standardWorkout(kind), standardTimer: true)" in library
assert "store.open(workout, start: true, standard: standardTimer)" in library
assert library.count("else if standardTimer { store.rememberStandardWorkout(workout) }") == 2
assert "store.switchBasicMode(to: value ? .stopwatch : .basic)" in timer
assert "store.adjustCountdown(by: delta)" in timer
assert "timerDefaults = try c.decodeIfPresent(TimerDefaults.self, forKey: .timerDefaults) ?? TimerDefaults()" in store
assert "if standard { data.timerDefaults.remember(workout) }" in section(store, "func open(_ workout:", "func change(")
assert "if standard { data.timerDefaults.remember(workout) }" in section(store, "func change(", "func switchBasicMode(")
assert "if idle && session.remembersStandardSettings == true" in section(store, "func adjustCountdown(", "func toggle()")
assert "Session(s.workout, remembersStandardSettings: s.remembersStandardSettings == true)" in section(store, "func reset(", "func finish(")
assert "var remembersStandardSettings: Bool?" in engine
assert "Standard timers remember your last settings" in settings
# Foreground voice prompts follow the actual timer timeline.
assert 'rest.duration >= 10' in engine and 'Double(rest.end - 6)' in engine
assert 'phases[i].duration >= 20' in engine and 'phases[i - 1].role == .work' in engine
assert 's.readyToWorkDue(from: last, to: now)' in store
assert 'cues.cue("Get ready to work", options: voiceOnly)' in store
assert 'voiceOnly.sound = false' in store and 'voiceOnly.haptics = false' in store
assert 'cues.cue("Workout Complete, Great Work", options: options)' in store
assert 'if alreadyAnnounced { completionOptions.voice = false }' in store
assert 'Voice coach says Get ready to work six seconds before work' in settings

assert 'Text("Timer name")' in library and 'TextField("Enter a name"' in library
assert 'Image(systemName: "pencil")' in section(library, "struct QuickTimeEditor: View", "struct Stats: View")
assert 'SecondsRow(title: "Rest", subtitle: "Between sets"' in library
assert 'add(.recovery, "Rest", recovery' in engine

info = plistlib.loads((ios / "App/Info.plist").read_bytes())
assert info["CFBundleDisplayName"] == "WT"
assert info["CFBundleSpokenName"] == "Workout Timer Pro"
assert info["CFBundleShortVersionString"] == "$(MARKETING_VERSION)"
assert info["CFBundleVersion"] == "$(CURRENT_PROJECT_VERSION)"
assert '"Workout timer", "Timer", "WT"' in main and "CSSearchableIndex.default().indexSearchableItems" in main
assert re.findall(r"MARKETING_VERSION\s*=\s*([^;]+);", project) == ["1.04"] * 6
assert re.findall(r"CURRENT_PROJECT_VERSION\s*=\s*([^;]+);", project) == ["12"] * 6
assert sorted(re.findall(r"PRODUCT_BUNDLE_IDENTIFIER\s*=\s*([^;]+);", project)) == sorted(["net.flyingmile.workouttimerpro"] * 2 + ["net.flyingmile.workouttimerpro.live"] * 2 + ["net.flyingmile.workouttimerpro.watchkitapp"] * 2)

assert "id6854870540?action=write-review" in settings and "Rate This App" in settings
assert 'store.reviewPending && scenePhase == .active && store.message == nil' in main
assert 'store.data.session == nil && !store.showingTimer && !store.showingUpgrade && !store.purchaseBusy' in main
assert main.count('requestReview()') == 1 and 'guard !Task.isCancelled, canRequestReview' in main
assert 'reviewProgress = try c.decodeIfPresent' in store
assert 'reviewProgress?.record(session, at: now)' in section(store, "func finish(", "func tick(")
assert 'count == 5 || count == 25' in engine
assert settings.index('Section("1.04 ·') < settings.index('Section("1.03 ·')
assert '?? "1.04"' in settings and '?? "12"' in settings
assert re.findall(r'TARGETED_DEVICE_FAMILY\s*=\s*([^;]+);', project) == ['"1,2"'] * 4 + ['4'] * 2
assert re.findall(r'IPHONEOS_DEPLOYMENT_TARGET\s*=\s*([^;]+);', project) == ['17.0'] * 2
assert not info.get("UIRequiresFullScreen", False)
orientations = {"UIInterfaceOrientation" + x for x in ("Portrait","LandscapeLeft","LandscapeRight")}
assert set(info["UISupportedInterfaceOrientations"]) == orientations
assert set(info["UISupportedInterfaceOrientations~ipad"]) == orientations | {"UIInterfaceOrientationPortraitUpsideDown"}
assert "reservedRegions(kind: .division)" in main and "options: .includeInactive" in main
assert "TimerLayout.choose(" in timer and "layout == .clockOnly ? .hidden" in timer
assert "Timer.publish" not in timer and "store.tick()" not in timer
assert "private var tickerTask: Task<Void, Never>?" in store
assert "guard tickerTask == nil else { return }" in store
assert "self.tick()" in section(store, "private func updateTicker()", "private func offerBackgroundAlerts()")
assert "updateTicker()" in section(store, "func reset(", "func finish(")
assert "updateTicker()" in section(store, "func foreground(", "func sync(")
assert "cues.schedule(current, options: options)" in section(store, "func sync()", "func open(")
assert store.index("cues.schedule(current, options: options)") < store.index("guard inForeground else { return }")
assert "offerBackgroundAlerts()" in section(store, "func toggle()", "func skip()")
assert "backgroundAlertPrompted" in engine and "alertAuthorization() == .notDetermined" in store
assert "store.setBackgroundAlerts($0)" in library
assert "geometry.size.width > geometry.size.height" not in timer
assert "if activeDivision { return .folded }" in engine
for source in (timer, main):
    assert "#available(iOS 27.1, *)" in source and "ArrangementView {" in source
    assert ".arrangementViewStyle(.split)" in source and "UIScreen.main" not in source
arrangement = section(timer, "ArrangementView {", ".arrangementViewStyle(.split)")
assert arrangement.index("clockPane(s)") < arrangement.index("secondary:") < arrangement.index("controlPane(s)")
assert 'store.reset(' not in section(timer, 'private func presentation(', 'private func setup(')
assert "iPhone or iPad" in main and "Custom intervals" in main
for file in ios.rglob("*"):
    if file.suffix in {".plist", ".xcprivacy"}:
        plistlib.loads(file.read_bytes())
    elif file.suffix == ".xcscheme":
        ET.parse(file)
    elif file.suffix == ".json":
        metadata = json.loads(file.read_text())
        if file.name == "Contents.json":
            for asset in metadata.get("images", []):
                if "filename" in asset:
                    assert (file.parent / asset["filename"]).is_file(), asset["filename"]
watch = (ios / "Watch/WatchMain.swift").read_text()
watch_store = (ios / "Watch/WatchStore.swift").read_text()
watch_info = plistlib.loads((ios / "Watch/Info.plist").read_bytes())
assert watch_info["WKRunsIndependentlyOfCompanionApp"] is True
assert watch_info["WKApplication"] is True
assert watch_info["WKCompanionAppBundleIdentifier"] == "net.flyingmile.workouttimerpro"
assert "WorkoutTimerWatch" in project and "Embed Watch Content" in project
assert "$(CONTENTS_FOLDER_PATH)/Watch" in project
assert "WATCHOS_DEPLOYMENT_TARGET = 10.0;" in project
assert "Circle().trim(from: 0, to: progress)" in watch
assert "digitalCrownRotation" in watch and "Kind.allCases" in watch
assert "StoreKit.Transaction.currentEntitlements" in watch_store and "AppStore.sync()" in watch_store
assert "net.flyingmile.workouttimerpro.lifetime" in watch_store
assert "WatchConnectivity" not in watch_store and "HealthKit" not in watch_store
assert "watchAlerts(at: Date()" in watch_store
assert "Train with the independent Apple Watch app" in settings
print("PASS: 1.04 build 12 universal source layout, actions, entitlement wiring, timer controls, native search metadata and project/asset configuration.")
print("Not a compiled iOS build or device test.")
