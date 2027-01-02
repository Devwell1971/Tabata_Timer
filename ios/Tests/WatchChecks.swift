import Foundation

@main
struct WatchChecks {
    static func main() throws {
        let t = Date(timeIntervalSince1970: 1000)
        func at(_ s: Double) -> Date { t.addingTimeInterval(s) }
        var state = WatchState()
        var tabata = Workout.preset(.tabata)
        tabata.work = 10; tabata.rest = 20; tabata.rounds = 2
        state.prepare(tabata)
        state.session?.resume(t)
        let session = state.session!
        let events = session.watchAlerts(at: t, voice: true)
        precondition(events.map(\.seconds) == [10,24,30,40,60])
        precondition(events.map(\.title) == ["Rest","Get ready to work","Work","Workout Complete, Great Work","Workout complete"])
        precondition(events.last?.finish == true)
        let silentEvents = session.watchAlerts(at: t, voice: false)
        precondition(silentEvents.map(\.seconds) == [10,30,40,60])
        precondition(silentEvents.map(\.title) == ["Rest","Work","Rest","Workout complete"])
        precondition(session.watchAlerts(at: at(25), voice: true).map(\.seconds) == [30,40,60])
        precondition(session.watchAlerts(at: t, voice: true, limit: 2).map(\.seconds) == [10,60])
        precondition(session.watchAlerts(at: at(60), voice: true).isEmpty)
        var paused = session
        paused.pause(at(14))
        precondition(paused.watchAlerts(at: at(100), voice: true).isEmpty)
        paused.resume(at(100))
        precondition(paused.boundary(24) == at(110))
        precondition(paused.watchAlerts(at: at(100), voice: true).first?.seconds == 24)
        paused.skip(at(101))
        precondition(paused.index(at(101)) == 2)
        precondition(paused.watchAlerts(at: at(101), voice: true).map(\.seconds) == [40,60])
        let restored = try JSONDecoder().decode(WatchState.self, from: JSONEncoder().encode(state))
        precondition(restored.session?.id == session.id)
        precondition(restored.session?.phase(at(35))?.role == .work)
        precondition(restored.defaults.workout(for: .tabata).work == 10)
        precondition(restored.defaults.workout(for: .basic).work == 300)

        // Finishing after suspension restores history at the true deadline, counts one trial.
        precondition(state.finish(at: at(200), purchased: false)?.date == at(60))
        precondition(state.remainingForTest == 9)
        precondition(state.finish(at: at(201), purchased: false) == nil)
        precondition(state.history.count == 1)
        let saved = try JSONDecoder().decode(WatchState.self, from: JSONEncoder().encode(state))
        precondition(saved.session == nil && saved.trial.remaining == 9 && saved.history.count == 1)

        state.prepare(tabata); state.session?.resume(t)
        precondition(state.finish(at: at(3), purchased: false, early: true) != nil)
        precondition(state.trial.remaining == 9)
        state.prepare(tabata); state.session?.resume(t)
        precondition(state.finish(at: at(60), purchased: true) != nil)
        precondition(state.trial.remaining == 9)
        state.prepare(.preset(.stopwatch)); state.session?.resume(t)
        state.session?.lap(at(4))
        precondition(state.finish(at: at(8), purchased: false)?.laps == [4])
        precondition(state.trial.remaining == 8)
        state.history.removeAll()
        precondition(state.trial.remaining == 8)
        var long = Workout.preset(.tabata); long.rounds = 99
        var longSession = Session(long); longSession.resume(t)
        let capped = longSession.watchAlerts(at: t, voice: true)
        precondition(capped.count == 60 && capped.last?.finish == true && capped.last?.seconds == Int(longSession.total))
        for kind in Kind.allCases {
            state.prepare(.preset(kind))
            precondition(state.session?.workout.kind == kind)
        }
        print("PASS: independent Watch state, persisted setup and sessions, wrist-down deadlines, recovery, trial, history, stopwatch and all timer modes")
    }
}

private extension WatchState {
    var remainingForTest: Int { trial.remaining }
}
