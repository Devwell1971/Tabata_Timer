import Foundation

// Watch-only persisted state, independent of connectivity and the companion app.
struct WatchHistoryEntry: Codable, Identifiable {
    let id: UUID
    let date: Date
    let workout: Workout
    let trained: Double
    let laps: [Double]
}

struct WatchState: Codable {
    var defaults = TimerDefaults()
    var options = Options()
    var session: Session?
    var history: [WatchHistoryEntry] = []
    var trial = TrialLedger()

    mutating func prepare(_ workout: Workout) {
        defaults.remember(workout)
        session = Session(workout, remembersStandardSettings: true)
    }

    // One atomic snapshot contains the history, trial ledger and session removal.
    @discardableResult
    mutating func finish(at now: Date, purchased: Bool, early: Bool = false) -> WatchHistoryEntry? {
        guard let s = session, s.stopwatch || s.complete(now) || early else { return nil }
        let trained = s.trained(now)
        let end = !s.stopwatch && s.complete(now) ? (s.boundary(Int(s.total)) ?? now) : now
        let entry = WatchHistoryEntry(id: s.id, date: end, workout: s.workout, trained: trained, laps: s.laps)
        session = nil
        guard trained > 0 else { return nil }
        if !history.contains(where: { $0.id == entry.id }) {
            history.insert(entry, at: 0)
            trial.record(s, at: now, purchased: purchased)
        }
        return entry
    }
}

struct WatchAlert: Equatable {
    var seconds: Int
    var title: String
    var finish = false
}

// Build absolute deadlines based on the same engine that renders the Watch dial.
// Bound pending notifications; always retain the real finish even for long plans.
extension Session {
    func watchAlerts(at now: Date, voice: Bool, limit: Int = 60) -> [WatchAlert] {
        guard running, !stopwatch, limit > 0, !complete(now) else { return [] }
        let first = index(now)
        let elapsedNow = elapsed(now)
        var result = [WatchAlert]()
        for i in first..<phases.count {
            let phase = phases[i]
            if i + 1 < phases.count {
                let following = phases[i + 1]
                if voice, (phase.role == .rest || phase.role == .recovery),
                   phase.duration >= 10, following.role == .work, Double(phase.end - 6) > elapsedNow {
                    result.append(.init(seconds: phase.end - 6, title: "Get ready to work"))
                }
                let finalRest = voice && following.role == .rest && following.duration >= 20 &&
                    phase.role == .work && !phases[(i + 2)...].contains(where: { $0.role == .work })
                if Double(phase.end) > elapsedNow {
                    result.append(.init(seconds: phase.end, title: finalRest ? "Workout Complete, Great Work" : following.label))
                }
            } else if Double(phase.end) > elapsedNow {
                result.append(.init(seconds: phase.end, title: "Workout complete", finish: true))
            }
        }
        guard result.count > limit else { return result }
        return Array(result.prefix(limit - 1)) + Array(result.suffix(1))
    }
}
