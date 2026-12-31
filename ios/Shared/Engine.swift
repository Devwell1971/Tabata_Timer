import Foundation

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
            if s < sets { add(.recovery, "Set break", recovery, rounds, s) }
        }
        add(.cooldown, "Cool down", cooldown)
        return result
    }
    var total: Int { phases().last?.end ?? 0 }
}

struct Session: Codable, Identifiable {
    let id: UUID
    var workout: Workout
    var phases: [Phase]
    private(set) var anchor: Date?
    private(set) var offset = 0.0
    private(set) var skipped = 0.0
    var laps = [Double]()

    init(_ w: Workout) {
        id = UUID(); workout = w; phases = w.phases()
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
