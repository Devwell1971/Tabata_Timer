import Foundation

enum Tone: String, CaseIterable, Codable {
    case horn = "Long horn", beep = "Beep", chime = "Chime"
    var file: String { "wtp-" + rawValue.lowercased().replacingOccurrences(of: " ", with: "-") + ".wav" }
}

struct Options: Codable {
    var theme = "System"
    var sound = true, voice = true, haptics = true, countdown = true, awake = true
    var alerts = false, live = true
    // Optional migration marker. Ask once in context, never overwrite a chosen setting.
    var backgroundAlertPrompted: Bool? = nil
    var tone: Tone = .horn
    // Optional for decoding existing v1.0 settings.
    var cueVolume: Double? = nil
    // Missing in older builds: enable the new default once, then retain the user's choice.
    var voiceDefaultApplied: Bool? = true
    mutating func applyVoiceDefaultIfNeeded() {
        guard voiceDefaultApplied != true else { return }
        voice = true
        voiceDefaultApplied = true
    }
    var soundLevel: Float { Float(min(1, max(0, cueVolume ?? 0.65))) }
    var speechLevel: Float { min(1, soundLevel * 1.6) }
}


enum Kind: String, CaseIterable, Codable, Identifiable {
    case basic = "Basic Timer", stopwatch = "Stopwatch", tabata = "Tabata", hiit = "HIIT"
    case emom = "EMOM", custom = "Custom intervals", circuit = "Circuit", run = "Run / Walk", amrap = "AMRAP"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .basic: return "timer"
        case .stopwatch: return "stopwatch"
        case .tabata: return "square.3.layers.3d"
        case .hiit: return "bolt.fill"
        case .emom: return "list.bullet"
        case .circuit: return "arrow.triangle.2.circlepath"
        case .run: return "figure.run"
        case .amrap: return "repeat"
        case .custom: return "slider.horizontal.3"
        }
    }
}

struct Phase: Codable, Equatable {
    enum Role: String, Codable { case warmup, work, rest, recovery, cooldown }
    var role: Role
    var label: String
    var start, end, round, set: Int
    var duration: Int { end - start }
}

struct Workout: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: Kind
    var name: String
    var work = 20, rest = 10, rounds = 8, sets = 1
    var recovery = 0, warmup = 0, cooldown = 0
    var finalRest = false
    var exercises = ""
    var favourite = false

    static func preset(_ kind: Kind) -> Workout {
        var w = Workout(kind: kind, name: kind.rawValue)
        switch kind {
        case .basic, .stopwatch: w.work = 300; w.rest = 0; w.rounds = 1
        case .tabata: w.finalRest = true
        case .hiit: w.work = 40; w.rest = 20; w.rounds = 12; w.warmup = 120; w.cooldown = 120
        case .emom: w.work = 45; w.rest = 15; w.rounds = 10; w.finalRest = true
        case .circuit:
            w.work = 40; w.rest = 20; w.sets = 2; w.recovery = 60
            w.warmup = 120; w.cooldown = 120; w.exercises = "Squats, Push-ups, Lunges, Mountain climbers"
        case .run: w.work = 120; w.rest = 60; w.warmup = 180; w.cooldown = 180
        case .amrap: w.work = 720; w.rounds = 1; w.rest = 0
        case .custom: w.name = "My intervals"
        }
        return w
    }

    func phases() -> [Phase] {
        if kind == .stopwatch { return [] }
        var result = [Phase]()
        let names = exercises.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        func add(_ role: Phase.Role, _ label: String, _ length: Int, _ r: Int = 0, _ s: Int = 0) {
            guard length > 0 else { return }
            let start = result.last?.end ?? 0
            result.append(Phase(role: role, label: label, start: start, end: start + length, round: r, set: s))
        }
        add(.warmup, "Warm up", warmup)
        for s in 1...max(1, sets) {
            for r in 1...max(1, rounds) {
                let label = names.isEmpty ? (kind == .run ? "Run" : "Work") : names[((s-1)*rounds+r-1) % names.count]
                add(.work, label, max(1, work), r, s)
                if r < rounds || finalRest { add(.rest, kind == .run ? "Walk" : "Rest", rest, r, s) }
            }
            if s < sets { add(.recovery, "Rest", recovery, rounds, s) }
        }
        add(.cooldown, "Cool down", cooldown)
        return result
    }
    var total: Int { phases().last?.end ?? 0 }

    // Quick times are independent snapshots of the full typed workout.
    static var defaultQuickTimes: [Workout] {
        var basic = preset(.basic); basic.name = "30 seconds"; basic.work = 30
        var tabata = preset(.tabata); tabata.name = "Tabata Classic"
        var hiit = preset(.hiit); hiit.name = "HIIT Burner"
        return [basic, tabata, hiit]
    }
    var isBasicMode: Bool { kind == .basic || kind == .stopwatch }
    var quickDetail: String {
        if kind == .basic { return "Countdown" }
        if kind == .stopwatch { return "Count up" }
        return "\(work)s / \(rest)s · \(rounds)r" + (sets > 1 ? " × \(sets)" : "")
    }
    mutating func setField(_ field: TimerField, value: Int) {
        switch field {
        case .countdown: work = min(86400, max(1, value))
        case .work:
            work = min(kind == .emom ? 60 : 3600, max(1, value))
            if kind == .emom { rest = 60 - work }
        case .rest:
            rest = min(kind == .emom ? 59 : 3600, max(0, value))
            if kind == .emom { work = 60 - rest }
        case .rounds: rounds = min(99, max(1, value))
        }
    }
}

// Standard presets are remembered independently from named quick times and saved workouts.
struct TimerDefaults: Codable {
    private var settings: [String: Workout] = [:]

    init() {}

    mutating func remember(_ workout: Workout) {
        var copy = workout
        copy.name = Workout.preset(workout.kind).name
        copy.favourite = false
        settings[workout.kind.rawValue] = copy
    }

    func workout(for kind: Kind) -> Workout {
        guard var copy = settings[kind.rawValue], copy.kind == kind else {
            return .preset(kind)
        }
        // A standard timer is a new workout, not an edit of a saved named item.
        copy.id = UUID()
        return copy
    }
}

struct Session: Codable, Identifiable {
    let id: UUID
    var workout: Workout
    var phases: [Phase]
    private(set) var anchor: Date?
    private(set) var offset = 0.0
    private(set) var skipped = 0.0
    var laps = [Double]()
    // Optional so an existing session can still be decoded after upgrading.
    var remembersStandardSettings: Bool?

    init(_ w: Workout, remembersStandardSettings: Bool = false) {
        id = UUID(); workout = w; phases = w.phases()
        self.remembersStandardSettings = remembersStandardSettings
    }
    var running: Bool { anchor != nil }
    var stopwatch: Bool { workout.kind == .stopwatch }
    var total: Double { Double(phases.last?.end ?? 0) }
    func elapsed(_ now: Date) -> Double {
        let seconds = offset + max(0, anchor.map { now.timeIntervalSince($0) } ?? 0)
        return stopwatch ? seconds : min(total, seconds)
    }
    func trained(_ now: Date) -> Double { max(0, elapsed(now) - skipped) }
    func complete(_ now: Date) -> Bool { !stopwatch && elapsed(now) >= total }
    func index(_ now: Date) -> Int {
        let time = elapsed(now)
        var low = 0, high = phases.count
        while low < high {
            let mid = (low + high) / 2
            if Double(phases[mid].end) > time { high = mid } else { low = mid + 1 }
        }
        return low
    }
    func phase(_ now: Date) -> Phase? {
        let i = index(now)
        return i < phases.count ? phases[i] : nil
    }
    // A long rest directly preceding work gets a single six-second spoken warning.
    // Never replay a stale warning when returning from suspension or after a skip.
    func readyToWorkDue(from previous: Date, to now: Date) -> Bool {
        guard running, !stopwatch else { return false }
        let i = index(now)
        guard i < phases.count - 1, index(previous) == i else { return false }
        let rest = phases[i]
        guard (rest.role == .rest || rest.role == .recovery),
              rest.duration >= 10, phases[i + 1].role == .work else { return false }
        let threshold = Double(rest.end - 6)
        let current = elapsed(now)
        return elapsed(previous) < threshold && current >= threshold && current < threshold + 1
    }

    // Only a rest after the very last work interval can receive the final-rest cue.
    func isFinalCelebrationRest(at now: Date) -> Bool {
        let i = index(now)
        guard i > 0, i < phases.count, phases[i].role == .rest,
              phases[i].duration >= 20, phases[i - 1].role == .work else { return false }
        return !phases[(i + 1)...].contains(where: { $0.role == .work })
    }
    func boundary(_ seconds: Int) -> Date? {
        anchor?.addingTimeInterval(Double(seconds) - offset)
    }
    mutating func resume(_ now: Date) {
        guard !running, !complete(now) else { return }
        anchor = now
    }
    mutating func pause(_ now: Date) {
        offset = elapsed(now); anchor = nil
    }
    mutating func skip(_ now: Date) {
        guard let p = phase(now) else { return }
        skipped += Double(p.end) - elapsed(now)
        offset = Double(p.end)
        if running { anchor = now }
    }
    mutating func lap(_ now: Date) {
        guard stopwatch, running else { return }
        laps.append(elapsed(now))
    }
    // Adding time moves the deadline without changing measured training time.
    mutating func adjust(_ delta: Int, at now: Date) {
        guard workout.kind == .basic else { return }
        workout.work = min(86400, max(Int(elapsed(now)) + 1, workout.work + delta))
        phases = workout.phases()
    }
    func pendingBoundaries(_ now: Date, limit: Int = 60) -> [Int] {
        guard running, !stopwatch, limit > 0 else { return [] }
        let indices = index(now)..<phases.count
        if indices.count <= limit { return Array(indices) }
        return Array(indices.prefix(limit - 1)) + [phases.count - 1]
    }
}

func clockText(_ seconds: Double, countUp: Bool = false) -> String {
    let t = max(0, Int(countUp ? floor(seconds) : ceil(seconds)))
    return t >= 3600 ? String(format: "%d:%02d:%02d", t/3600, (t/60)%60, t%60)
        : String(format: "%02d:%02d", t/60, t%60)
}

enum TimerField: String, Identifiable {
    case countdown, work, rest, rounds
    var id: String { rawValue }
    var label: String {
        switch self {
        case .countdown: return "Set time"
        case .work: return "Work time"
        case .rest: return "Rest time"
        case .rounds: return "Rounds"
        }
    }
    func value(in workout: Workout) -> Int {
        switch self {
        case .countdown, .work: return workout.work
        case .rest: return workout.rest
        case .rounds: return workout.rounds
        }
    }
    func limits(in workout: Workout) -> ClosedRange<Int> {
        switch self {
        case .countdown: return 1...86400
        case .work: return 1...(workout.kind == .emom ? 60 : 3600)
        case .rest: return 0...(workout.kind == .emom ? 59 : 3600)
        case .rounds: return 1...99
        }
    }
}


// Independent of editable workout history: a completion cannot be counted twice.
struct TrialLedger: Codable, Equatable {
    static let limit = 10
    private(set) var completedIDs: [UUID]

    init(completedIDs: [UUID] = []) {
        var seen = Set<UUID>()
        self.completedIDs = Array(completedIDs.filter { seen.insert($0).inserted }.prefix(Self.limit))
    }

    private enum CodingKeys: String, CodingKey { case completedIDs }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(completedIDs: try values.decodeIfPresent([UUID].self, forKey: .completedIDs) ?? [])
    }

    var remaining: Int { max(0, Self.limit - completedIDs.count) }
    func canStart(purchased: Bool) -> Bool { purchased || remaining > 0 }

    // The stopwatch has no predetermined finish: deliberately saving it is a completion.
    // A timed session saved early is retained in history but does not use an allowance.
    @discardableResult
    mutating func record(_ session: Session, at now: Date, purchased: Bool) -> Bool {
        guard !purchased, remaining > 0, session.trained(now) > 0,
              session.stopwatch || session.complete(now),
              !completedIDs.contains(session.id) else { return false }
        completedIDs.append(session.id)
        return true
    }

    func merging(_ other: TrialLedger) -> TrialLedger {
        TrialLedger(completedIDs: completedIDs + other.completedIDs)
    }
}

// Count free and paid completions independently of editable Stats and purchase eligibility.
struct ReviewProgress: Codable {
    private(set) var count: Int
    private var lastID: UUID?

    init(previousFreeWorkouts: Int = 0) {
        count = min(10, max(0, previousFreeWorkouts))
    }

    mutating func record(_ session: Session, at now: Date) -> Bool {
        guard count < 25, lastID != session.id, session.trained(now) > 0,
              session.stopwatch || session.complete(now) else { return false }
        lastID = session.id
        count += 1
        return count == 5 || count == 25
    }
}

// A window can change shape during a workout. The choice of presentation is
// independent of the timer, its session identifier and the trial ledger.
enum TimerLayout: Equatable {
    case clockOnly, stacked, columns, folded

    static func choose(size: CGSize, compactHeight: Bool, phone: Bool,
                       innerDisplay: Bool, activeDivision: Bool) -> TimerLayout {
        if activeDivision { return .folded }
        if phone && compactHeight && !innerDisplay && size.width > size.height {
            return .clockOnly
        }
        let minimumWidth: CGFloat = innerDisplay ? 520 : 640
        return size.width >= minimumWidth ? .columns : .stacked
    }

    static func dialSize(in size: CGSize, separate: Bool, basic: Bool) -> CGFloat {
        let available = max(0, size.width - 32)
        if separate {
            return min(available, max(0, size.height - 32), 640)
        }
        // Make room for the main action on short phones. The entire column
        // scrolls if large text or windowing needs additional vertical space.
        let maxDiameter: CGFloat = size.width >= 500 ? 462 : (basic ? 368 : 306)
        let fraction: CGFloat = basic ? 0.48 : 0.38
        return min(available, max(178, size.height * fraction), maxDiameter)
    }
}
