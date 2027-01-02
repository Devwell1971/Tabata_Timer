import SwiftUI
import StoreKit
import Security
import UserNotifications

struct ResultEntry: Identifiable, Codable {
    var id: UUID
    var date: Date
    var workout: Workout
    var duration: Double
    var laps: [Double]
}

struct TrainingData: Codable {
    var library = [Workout]()
    var history = [ResultEntry]()
    var options = Options()
    var session: Session?
    var quickTimes = Workout.defaultQuickTimes
    var trial = TrialLedger()
    var reviewProgress: ReviewProgress?
    var timerDefaults = TimerDefaults()

    private enum CodingKeys: String, CodingKey { case library, history, options, session, quickTimes, trial, reviewProgress, timerDefaults }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        library = try c.decodeIfPresent([Workout].self, forKey: .library) ?? []
        history = try c.decodeIfPresent([ResultEntry].self, forKey: .history) ?? []
        options = try c.decodeIfPresent(Options.self, forKey: .options) ?? Options()
        options.applyVoiceDefaultIfNeeded()
        session = try c.decodeIfPresent(Session.self, forKey: .session)
        // Keep a previously saved session's timing/ID intact while refreshing its recovery label.
        if var restoredSession = session {
            for index in restoredSession.phases.indices where restoredSession.phases[index].role == .recovery {
                restoredSession.phases[index].label = "Rest"
            }
            session = restoredSession
        }
        // Missing field is an existing v1.0 installation; never replace its history or library.
        quickTimes = try c.decodeIfPresent([Workout].self, forKey: .quickTimes) ?? Workout.defaultQuickTimes
        reviewProgress = try c.decodeIfPresent(ReviewProgress.self, forKey: .reviewProgress)
        timerDefaults = try c.decodeIfPresent(TimerDefaults.self, forKey: .timerDefaults) ?? TimerDefaults()
        trial = try c.decodeIfPresent(TrialLedger.self, forKey: .trial) ?? TrialLedger()
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var data = TrainingData()
    @Published var message: String?
    @Published var showingTimer = false
    @Published private(set) var reviewPending = false

    func consumeReview() { reviewPending = false }
    @Published var now = Date()
    @Published var showingUpgrade = false
    @Published private(set) var isPro = false
    @Published private(set) var lifetimeProduct: Product?
    @Published private(set) var purchaseBusy = false
    @Published private(set) var loadingProduct = false
    @Published private(set) var purchaseNotice: String?
    @Published private(set) var restoreNotice: String?
    @Published private(set) var restoringPurchases = false
    @Published private(set) var entitlementChecked = false

    static let lifetimeProductID = "net.flyingmile.workouttimerpro.lifetime"
    private var entitlementListener: Task<Void, Never>?
    private var entitlementGeneration = 0
    private var entitlementRefreshDeferred = false
    var trialRemaining: Int { data.trial.remaining }
    var canStartWorkout: Bool { data.trial.canStart(purchased: isPro) }
    var upgradeTitle: String {
        lifetimeProduct.map { "Unlock forever · " + $0.displayPrice } ?? "Unlock lifetime access"
    }
    let cues = Cues()
    private let file = URL.applicationSupportDirectory.appending(path: "training-v1.json")
    private var writable = true
    private var inForeground = false
    private var tickerTask: Task<Void, Never>?
    private var alertPermissionTask: Task<Void, Never>?
    private var previousSecond = -1
    private var finalRestAnnouncement: UUID?
    var options: Options { data.options }

    init() {
        #if DEBUG
        print("[WorkoutTimer] Initialising workout data")
        #endif
        cues.report = { [weak self] message in
            DispatchQueue.main.async { [weak self] in self?.message = message }
        }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                data = try JSONDecoder().decode(TrainingData.self, from: Data(contentsOf: file))
            }
        } catch {
            writable = false
            message = "Saved data could not be opened. Changes will stay in memory to protect the existing file. Try reopening after unlocking your phone."
        }
        if let backup = TrialKeychain.read() {
            data.trial = data.trial.merging(backup)
        }
        if !data.trial.completedIDs.isEmpty { TrialKeychain.save(data.trial) }
        // Old saves record free completions reliably. Stats can include early finishes.
        if data.reviewProgress == nil {
            data.reviewProgress = ReviewProgress(previousFreeWorkouts: data.trial.completedIDs.count)
        }
        showingTimer = data.session != nil
        // StoreKit provides the proof of a paid unlock, not a writable local Boolean.
        entitlementListener = Task { [weak self] in
            for await update in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { return }
                guard case .verified(let transaction) = update,
                      transaction.productID == Self.lifetimeProductID else { continue }
                await self?.refreshEntitlement()
                await transaction.finish()
                // An explicit restore has its own visible outcome. Do not dismiss
                // that screen when StoreKit also delivers its transaction update.
                if transaction.revocationDate == nil,
                   let self, !self.restoringPurchases, self.restoreNotice == nil {
                    self.completeUpgradeIfOwned()
                }
            }
        }
        Task { [weak self] in
            await self?.refreshEntitlement()
            await self?.loadLifetimeProduct()
        }
        #if DEBUG
        print("[WorkoutTimer] Workout data ready. Restoring timer: \(showingTimer)")
        #endif
    }
    deinit {
        entitlementListener?.cancel()
        tickerTask?.cancel()
        alertPermissionTask?.cancel()
    }

    private enum LifetimeEntitlement: Equatable { case owned, notFound, unverified }

    private func readLifetimeEntitlement() async -> LifetimeEntitlement {
        var result: LifetimeEntitlement = .notFound
        for await verification in StoreKit.Transaction.currentEntitlements {
            switch verification {
            case .verified(let transaction):
                if transaction.productID == Self.lifetimeProductID,
                   transaction.productType == .nonConsumable,
                   transaction.revocationDate == nil {
                    return .owned
                }
            case .unverified(let transaction, _):
                if transaction.productID == Self.lifetimeProductID {
                    result = .unverified
                }
            }
        }
        return result
    }

    private func applyLifetimeEntitlement(_ result: LifetimeEntitlement) {
        isPro = result == .owned
        entitlementChecked = true
    }

    func refreshEntitlement() async {
        // Apple's authentication sheet can make the scene inactive and then active.
        // A foreground refresh must not supersede the explicit restore's check.
        guard !restoringPurchases else {
            entitlementRefreshDeferred = true
            return
        }
        entitlementGeneration += 1
        let generation = entitlementGeneration
        let result = await readLifetimeEntitlement()
        guard generation == entitlementGeneration, !restoringPurchases else { return }
        applyLifetimeEntitlement(result)
    }

    func loadLifetimeProduct() async {
        guard lifetimeProduct == nil, !loadingProduct else { return }
        loadingProduct = true
        defer { loadingProduct = false }
        do {
            lifetimeProduct = try await Product.products(for: [Self.lifetimeProductID])
                .first(where: { $0.id == Self.lifetimeProductID && $0.type == .nonConsumable })
        } catch {
            lifetimeProduct = nil
        }
    }

    func openUpgrade() {
        guard !purchaseBusy else { return }
        purchaseNotice = nil
        restoreNotice = nil
        showingUpgrade = true
        Task { [weak self] in
            await self?.refreshEntitlement()
            await self?.loadLifetimeProduct()
        }
    }

    private func completeUpgradeIfOwned() {
        guard isPro else { return }
        if showingUpgrade { purchaseNotice = "Lifetime access is active. Enjoy unlimited workouts!" }
        showingUpgrade = false
    }

    func purchaseLifetime() async {
        guard !purchaseBusy else { return }
        purchaseBusy = true
        purchaseNotice = nil
        restoreNotice = nil
        defer { purchaseBusy = false }
        await refreshEntitlement()
        if isPro { completeUpgradeIfOwned(); return }
        await loadLifetimeProduct()
        guard let product = lifetimeProduct else {
            purchaseNotice = "The App Store price is unavailable. Please check your connection and try again."
            return
        }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification,
                      transaction.productID == Self.lifetimeProductID,
                      transaction.revocationDate == nil else {
                    purchaseNotice = "The purchase could not be verified. Try Restore purchases."
                    return
                }
                entitlementGeneration += 1
                isPro = true
                entitlementChecked = true
                await transaction.finish()
                completeUpgradeIfOwned()
            case .pending:
                purchaseNotice = "Your purchase is awaiting approval. Access unlocks when Apple confirms it."
            case .userCancelled:
                break
            @unknown default:
                purchaseNotice = "The App Store returned an unexpected result. Please try again."
            }
        } catch {
            purchaseNotice = "The purchase could not be completed. Please try again or restore a previous purchase."
        }
    }

    func restoreLifetime() async {
        guard !purchaseBusy else { return }
        purchaseBusy = true
        restoringPurchases = true
        purchaseNotice = nil
        restoreNotice = nil
        // Invalidate a launch/foreground lookup that was already running.
        entitlementGeneration += 1
        defer {
            restoringPurchases = false
            purchaseBusy = false
            if entitlementRefreshDeferred || !entitlementChecked {
                entitlementRefreshDeferred = false
                Task { [weak self] in await self?.refreshEntitlement() }
            }
        }
        do {
            // No product-price lookup is needed: restoring does not purchase again.
            try await AppStore.sync()
            // The synchronized scan covers refreshes requested before this point.
            entitlementRefreshDeferred = false
            let restored = await readLifetimeEntitlement()
            applyLifetimeEntitlement(restored)
            switch restored {
            case .owned:
                restoreNotice = "Lifetime access restored. Enjoy unlimited workouts!"
            case .notFound:
                restoreNotice = "No lifetime purchase was found. Use the same Apple Account used to purchase Lifetime Pro."
            case .unverified:
                restoreNotice = "Apple returned a purchase that could not be verified. Try restoring again."
            }
        } catch StoreKitError.userCancelled {
            restoreNotice = "Restore cancelled. You can try again at any time."
        } catch {
            restoreNotice = "Apple could not synchronize purchases. Check your connection and Apple Account, then try again."
        }
    }

    func persist() {
        guard writable else { return }
        do { try JSONEncoder().encode(data).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        catch {
            DispatchQueue.main.async { [weak self] in
                self?.message = "Unable to save training data. Check available storage."
            }
        }
    }
    func saveWorkout(_ workout: Workout) {
        if let i = data.library.firstIndex(where: { $0.id == workout.id }) { data.library[i] = workout }
        else { data.library.append(workout) }
        persist()
    }
    func saveQuickTime(_ workout: Workout) {
        if let index = data.quickTimes.firstIndex(where: { $0.id == workout.id }) {
            data.quickTimes[index] = workout
        } else { data.quickTimes.insert(workout, at: 0) }
        persist()
    }
    func deleteQuickTime(_ id: UUID) {
        data.quickTimes.removeAll { $0.id == id }; persist()
    }
    // The store owns timing, not a presented SwiftUI view. Only one task ticks
    // a running foreground session; navigation and view recreation cannot stop it.
    private func updateTicker() {
        guard inForeground, data.session?.running == true else {
            tickerTask?.cancel()
            tickerTask = nil
            return
        }
        guard tickerTask == nil else { return }
        tickerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                guard !Task.isCancelled, let self else { return }
                self.tick()
            }
        }
    }

    // Request system notification permission when starting a workout for the first
    // time, not on launch. Existing authorized users who disabled alerts keep that
    // preference. A denied request still permits all foreground timer features.
    private func offerBackgroundAlerts() {
        guard options.sound, options.soundLevel > 0,
              data.options.backgroundAlertPrompted != true,
              alertPermissionTask == nil else { return }
        data.options.backgroundAlertPrompted = true
        persist()
        guard !options.alerts else { return }
        alertPermissionTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { self.alertPermissionTask = nil } }
            guard await self.cues.alertAuthorization() == .notDetermined, !Task.isCancelled else { return }
            let allowed = await self.cues.requestAlerts()
            guard !Task.isCancelled else { return }
            if allowed {
                self.data.options.alerts = true
                self.sync()
            }
        }
    }

    func setBackgroundAlerts(_ enabled: Bool) {
        alertPermissionTask?.cancel()
        alertPermissionTask = nil
        data.options.backgroundAlertPrompted = true
        if !enabled {
            data.options.alerts = false
            sync()
            return
        }
        persist()
        alertPermissionTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { self.alertPermissionTask = nil } }
            let allowed = await self.cues.requestAlerts()
            guard !Task.isCancelled else { return }
            self.data.options.alerts = allowed
            self.sync()
            if !allowed { self.message = "Allow notifications in your device settings to hear background workout alerts." }
        }
    }

    func foreground(_ active: Bool) {
        inForeground = active
        if active { Task { [weak self] in await self?.refreshEntitlement() } }
        // There is no audio, notification or Live Activity work on a fresh launch.
        // Timer actions, preferences and saved workouts persist their own updates.
        guard data.session != nil else { updateTicker(); return }
        UIApplication.shared.isIdleTimerDisabled = active && data.session?.running == true && options.awake
        if active {
            tick(silent: true)
            guard data.session != nil else { return }
            if data.session?.running == true && (options.sound || options.voice) { cues.activate() }
            sync()
        } else { cues.stop(); persist() }
        updateTicker()
    }
    func sync() {
        persist()
        let current = data.session
        // Only schedule on state changes, including permission granted while the
        // app is inactive; notifications stay armed if iOS suspends the process.
        cues.schedule(current, options: options)
        updateTicker()
        guard inForeground else { return }
        UIApplication.shared.isIdleTimerDisabled = current?.running == true && options.awake
        cues.display(current, enabled: options.live && (current?.running == true || (current?.elapsed(now) ?? 0) > 0))
    }
    func standardWorkout(_ kind: Kind) -> Workout {
        data.timerDefaults.workout(for: kind)
    }

    func rememberStandardWorkout(_ workout: Workout) {
        data.timerDefaults.remember(workout)
        persist()
    }

    func open(_ workout: Workout, start: Bool = false, standard: Bool = false) {
        guard data.session == nil else { showingTimer = true; return }
        guard canStartWorkout else { openUpgrade(); return }
        now = Date()
        reviewPending = false
        data.session = Session(workout, remembersStandardSettings: standard)
        if standard { data.timerDefaults.remember(workout) }
        showingTimer = true
        if start { toggle() } else { persist() }
    }
    func change(_ workout: Workout) {
        guard let session = data.session, !session.running, session.elapsed(now) == 0 else { return }
        let standard = session.remembersStandardSettings == true
        data.session = Session(workout, remembersStandardSettings: standard)
        if standard { data.timerDefaults.remember(workout) }
        persist()
    }

    func switchBasicMode(to kind: Kind) {
        let standard = data.session?.remembersStandardSettings == true
        change(standard ? standardWorkout(kind) : .preset(kind))
    }

    func adjustCountdown(by seconds: Int) {
        now = Date()
        guard var session = data.session, session.workout.kind == .basic else { return }
        let idle = !session.running && session.elapsed(now) == 0
        session.adjust(seconds, at: now)
        data.session = session
        // Mid-workout extensions/reductions are session-only, not a new default.
        if idle && session.remembersStandardSettings == true {
            data.timerDefaults.remember(session.workout)
        }
        sync()
    }

    private func announcePhase(_ session: Session, fallback: String) {
        if session.isFinalCelebrationRest(at: now), options.voice, options.speechLevel > 0 {
            finalRestAnnouncement = session.id
            cues.cue("Workout Complete, Great Work", options: options)
        } else {
            cues.cue(session.phase(now)?.label ?? fallback, options: options)
        }
    }

    func toggle() {
        now = Date()
        guard var s = data.session else { return }
        if s.complete(now) { finish(s); return }
        if s.running {
            s.pause(now); cues.stop()
        } else {
            let starting = s.elapsed(now) == 0
            if starting && !canStartWorkout { openUpgrade(); return }
            s.resume(now)
            if options.sound || options.voice { cues.activate() }
            if starting {
                announcePhase(s, fallback: "Start")
            }
        }
        previousSecond = -1
        data.session = s
        sync()
        if s.running && !s.stopwatch { offerBackgroundAlerts() }
    }
    func skip() {
        now = Date()
        guard var s = data.session else { return }
        guard s.running || s.elapsed(now) > 0 else { return }
        s.skip(now)
        if s.complete(now) { finish(s); return }
        data.session = s
        if s.running { announcePhase(s, fallback: "Work") }
        previousSecond = -1
        sync()
    }
    func reset(close: Bool = false) {
        cues.stop()
        finalRestAnnouncement = nil
        if let s = data.session {
            data.session = close ? nil : Session(s.workout, remembersStandardSettings: s.remembersStandardSettings == true)
        }
        previousSecond = -1
        if close { showingTimer = false }
        updateTicker()
        persist()
        UIApplication.shared.isIdleTimerDisabled = false
        cues.schedule(nil, options: options)
        cues.display(nil, enabled: false)
    }
    func finish(_ session: Session, silent: Bool = false) {
        guard session.id == data.session?.id else { return }
        let duration = session.trained(now)
        let end = session.stopwatch ? now : session.boundary(Int(session.total)) ?? now
        let usedFreeWorkout = data.trial.record(session, at: now, purchased: isPro)
        if usedFreeWorkout { TrialKeychain.save(data.trial) }
        if duration > 0, !data.history.contains(where: { $0.id == session.id }) {
            reviewPending = data.reviewProgress?.record(session, at: now) == true
            data.history.insert(ResultEntry(id: session.id, date: end, workout: session.workout, duration: duration, laps: session.laps), at: 0)
        }
        let alreadyAnnounced = finalRestAnnouncement == session.id
        reset(close: true)
        if !silent {
            if options.sound || options.voice { cues.activate() }
            var completionOptions = options
            if alreadyAnnounced { completionOptions.voice = false }
            cues.cue("Workout complete. Great job!", options: completionOptions)
        }
        let status = session.stopwatch || session.complete(now) ? "complete" : "saved early"
        let result = duration > 0 ? "\(session.workout.name) \(status) · \(clockText(duration)) saved in Stats." : "No training time to save."
        if usedFreeWorkout {
            message = result + (trialRemaining == 0 ? "\n\nYou’ve completed all 10 free workouts. Unlock lifetime access before your next workout." : "\n\n\(trialRemaining) free workout" + (trialRemaining == 1 ? "" : "s") + " remaining.")
        } else { message = result }
    }
    func tick(silent: Bool = false) {
        guard inForeground, let s = data.session, s.running else { return }
        let last = now
        now = Date()
        if s.complete(now) { finish(s, silent: silent); return }
        guard !silent, let p = s.phase(now) else { return }
        let left = Int(ceil(Double(p.end) - s.elapsed(now)))
        if s.index(last) != s.index(now) {
            announcePhase(s, fallback: p.label)
        } else if s.readyToWorkDue(from: last, to: now), options.voice, options.speechLevel > 0 {
            var voiceOnly = options
            voiceOnly.sound = false
            voiceOnly.haptics = false
            cues.cue("Get ready to work", options: voiceOnly)
        } else if left <= 3 && left != previousSecond && options.sound && options.countdown && p.duration > 3 {
            cues.tick(options: options)
        }
        previousSecond = left
    }
}


// Redundant on-device ledger helps retain the allowance if local history is deleted or the
// app is reinstalled. Keychain is not a cross-device trial/account service.
private enum TrialKeychain {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "net.flyingmile.workouttimerpro.trial",
         kSecAttrAccount as String: "completed-workouts-v1"]
    }
    static func read() -> TrialLedger? {
        var lookup = query
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess,
              let bytes = result as? Data else { return nil }
        return try? JSONDecoder().decode(TrialLedger.self, from: bytes)
    }
    static func save(_ ledger: TrialLedger) {
        let merged = read().map { ledger.merging($0) } ?? ledger
        guard let bytes = try? JSONEncoder().encode(merged) else { return }
        let update = [kSecValueData as String: bytes]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var entry = query
            entry[kSecValueData as String] = bytes
            entry[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            _ = SecItemAdd(entry as CFDictionary, nil)
        }
    }
}
