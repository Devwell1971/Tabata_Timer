import SwiftUI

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

    private enum CodingKeys: String, CodingKey { case library, history, options, session, quickTimes }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        library = try c.decodeIfPresent([Workout].self, forKey: .library) ?? []
        history = try c.decodeIfPresent([ResultEntry].self, forKey: .history) ?? []
        options = try c.decodeIfPresent(Options.self, forKey: .options) ?? Options()
        options.applyVoiceDefaultIfNeeded()
        session = try c.decodeIfPresent(Session.self, forKey: .session)
        // Missing field is an existing v1.0 installation; never replace its history or library.
        quickTimes = try c.decodeIfPresent([Workout].self, forKey: .quickTimes) ?? Workout.defaultQuickTimes
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var data = TrainingData()
    @Published var message: String?
    @Published var showingTimer = false
    @Published var now = Date()
    let cues = Cues()
    private let file = URL.applicationSupportDirectory.appending(path: "training-v1.json")
    private var writable = true
    private var inForeground = false
    private var previousSecond = -1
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
        showingTimer = data.session != nil
        #if DEBUG
        print("[WorkoutTimer] Workout data ready. Restoring timer: \(showingTimer)")
        #endif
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
    func foreground(_ active: Bool) {
        inForeground = active
        // There is no audio, notification or Live Activity work on a fresh launch.
        // Timer actions, preferences and saved workouts persist their own updates.
        guard data.session != nil else { return }
        UIApplication.shared.isIdleTimerDisabled = active && data.session?.running == true && options.awake
        if active {
            tick(silent: true)
            guard data.session != nil else { return }
            if data.session?.running == true && (options.sound || options.voice) { cues.activate() }
            sync()
        } else { cues.stop(); persist() }
    }
    func sync() {
        persist()
        guard inForeground else { return }
        let current = data.session
        UIApplication.shared.isIdleTimerDisabled = current?.running == true && options.awake
        cues.schedule(current, options: options)
        cues.display(current, enabled: options.live && (current?.running == true || (current?.elapsed(now) ?? 0) > 0))
    }
    func open(_ workout: Workout, start: Bool = false) {
        guard data.session == nil else { showingTimer = true; return }
        now = Date()
        data.session = Session(workout)
        showingTimer = true
        if start { toggle() } else { persist() }
    }
    func change(_ workout: Workout) {
        guard let session = data.session, !session.running, session.elapsed(now) == 0 else { return }
        data.session = Session(workout); persist()
    }
    func toggle() {
        now = Date()
        guard var s = data.session else { return }
        if s.complete(now) { finish(s); return }
        if s.running {
            s.pause(now); cues.stop()
        } else {
            let starting = s.elapsed(now) == 0
            s.resume(now)
            if options.sound || options.voice { cues.activate() }
            if starting {
                cues.cue(s.phase(now)?.label ?? "Start", options: options)
            }
        }
        previousSecond = -1
        data.session = s
        sync()
    }
    func skip() {
        now = Date()
        guard var s = data.session else { return }
        s.skip(now)
        if s.complete(now) { finish(s); return }
        data.session = s
        if s.running { cues.cue(s.phase(now)?.label ?? "Work", options: options) }
        sync()
    }
    func reset(close: Bool = false) {
        cues.stop()
        if let s = data.session { data.session = close ? nil : Session(s.workout) }
        previousSecond = -1
        if close { showingTimer = false }
        persist()
        UIApplication.shared.isIdleTimerDisabled = false
        cues.schedule(nil, options: options)
        cues.display(nil, enabled: false)
    }
    func finish(_ session: Session, silent: Bool = false) {
        guard session.id == data.session?.id else { return }
        let duration = session.trained(now)
        let end = session.stopwatch ? now : session.boundary(Int(session.total)) ?? now
        if duration > 0, !data.history.contains(where: { $0.id == session.id }) {
            data.history.insert(ResultEntry(id: session.id, date: end, workout: session.workout, duration: duration, laps: session.laps), at: 0)
        }
        reset(close: true)
        if !silent {
            if options.sound || options.voice { cues.activate() }
            cues.cue("Workout complete. Great job!", options: options)
        }
        message = duration > 0 ? "\(session.workout.name) complete · \(clockText(duration)) saved in Stats." : "No training time to save."
    }
    func tick(silent: Bool = false) {
        guard inForeground, let s = data.session, s.running else { return }
        let last = now
        now = Date()
        if s.complete(now) { finish(s, silent: silent); return }
        guard !silent, let p = s.phase(now) else { return }
        let left = Int(ceil(Double(p.end) - s.elapsed(now)))
        if s.index(last) != s.index(now) {
            cues.cue(p.label, options: options)
        } else if left <= 3 && left != previousSecond && options.sound && options.countdown && p.duration > 3 {
            cues.tick(options: options)
        }
        previousSecond = left
    }
}
