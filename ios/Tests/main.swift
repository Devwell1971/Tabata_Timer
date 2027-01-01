import Foundation

let start = Date(timeIntervalSince1970: 1000)
func at(_ t: Double) -> Date { start.addingTimeInterval(t) }
var timer = Session(.preset(.tabata))
precondition(timer.total == 240 && timer.phases.count == 16)
timer.resume(start)
precondition(timer.index(at(19.9)) == 0 && timer.index(at(20)) == 1)
precondition(timer.index(at(30)) == 2 && timer.index(at(200.5)) == 13)
timer.pause(at(21))
precondition(timer.elapsed(at(90)) == 21 && timer.pendingBoundaries(at(90)).isEmpty)
timer.resume(at(91))
timer.skip(at(93))
precondition(timer.index(at(93)) == 2 && timer.trained(at(93)) == 23)
precondition(timer.boundary(50) == at(113))
let copy = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(timer))
precondition(copy.complete(at(303)) && copy.trained(at(400)) == 233)
var custom = Workout.preset(.custom)
custom.sets = 2; custom.rounds = 2; custom.warmup = 3; custom.cooldown = 5
custom.recovery = 7; custom.exercises = "A, B, C"
precondition(custom.total == 115)
precondition(custom.phases().map(\.label) == ["Warm up","A","Rest","B","Rest","C","Rest","A","Cool down"])
precondition(custom.phases().filter { $0.role == .recovery }.map(\.duration) == [7])
// v1.03: all interval types retain recovery durations with the new visible Rest label.
for kind in Kind.allCases where kind != .stopwatch {
    var test = Workout.preset(kind)
    test.sets = 2; test.recovery = 60
    let recovery = test.phases().filter { $0.role == .recovery }
    precondition(recovery.count == 1 && recovery[0].label == "Rest" && recovery[0].duration == 60)
}
custom.rest = 0; custom.rounds = 99
var long = Session(custom); long.resume(start)
precondition(long.pendingBoundaries(start).count == 60 && long.pendingBoundaries(start).last == long.phases.count - 1)
var basic = Session(.preset(.basic)); basic.resume(start); basic.adjust(-300, at: at(3))
precondition(basic.total == 4 && basic.trained(at(3)) == 3)
var watch = Session(.preset(.stopwatch)); watch.resume(start); watch.lap(at(1.5)); watch.pause(at(2))
precondition(watch.laps == [1.5] && watch.elapsed(at(100)) == 2 && !watch.complete(at(100)))
precondition(clockText(59.1) == "01:00" && clockText(59.1, countUp: true) == "00:59")
precondition(Workout.preset(.emom).total == 600)
for kind in Kind.allCases where kind != .stopwatch {
    var s = Session(.preset(kind)); s.resume(start)
    for (i, phase) in s.phases.enumerated() {
        precondition(s.index(at(Double(phase.start))) == i)
        precondition(s.index(at(Double(phase.end))) == i + 1)
    }
}
// v1.01: independent, typed quick-time snapshots and numeric field constraints.
let defaults = Workout.defaultQuickTimes
precondition(defaults.map(\.kind) == [.basic, .tabata, .hiit])
precondition(defaults[0].work == 30 && defaults[1].total == 240)
var quick = defaults[1]
quick.setField(.work, value: 45); quick.setField(.rest, value: 15); quick.setField(.rounds, value: 12)
precondition(quick.total == 720 && defaults[1].work == 20 && defaults[1].rounds == 8)
let restored = try JSONDecoder().decode([Workout].self, from: JSONEncoder().encode([quick, defaults[2]]))
precondition(restored == [quick, defaults[2]])
var emom = Workout.preset(.emom)
emom.setField(.work, value: 35); precondition(emom.work == 35 && emom.rest == 25)
emom.setField(.rest, value: 15); precondition(emom.work == 45 && emom.rest == 15)
var short = Workout.preset(.basic)
short.setField(.countdown, value: 0); precondition(short.work == 1)
short.setField(.countdown, value: 100000); precondition(short.work == 86400)
for delta in [15, 30, 45, 60, -15, -30, -45, -60] {
    var test = Workout.preset(.basic)
    test.setField(.countdown, value: test.work + delta)
    precondition(test.work == 300 + delta)
}
var edge = Workout.preset(.basic)
edge.setField(.countdown, value: 15)
edge.setField(.countdown, value: edge.work - 60)
precondition(edge.work == 1)
edge.setField(.countdown, value: 86390)
edge.setField(.countdown, value: edge.work + 60)
precondition(edge.work == 86400)
// Default-on voice and one-time migration, without losing other legacy preferences.
precondition(Options().voice)
let oldSettings = Data(#"{"theme":"Dark","sound":false,"voice":false,"haptics":true,"countdown":true,"awake":true,"alerts":false,"live":true,"tone":"Long horn"}"#.utf8)
var settings = try JSONDecoder().decode(Options.self, from: oldSettings)
precondition(settings.voiceDefaultApplied == nil)
settings.applyVoiceDefaultIfNeeded()
precondition(settings.voice && settings.theme == "Dark" && !settings.sound)
settings.voice = false
var savedSettings = try JSONDecoder().decode(Options.self, from: JSONEncoder().encode(settings))
savedSettings.applyVoiceDefaultIfNeeded()
precondition(!savedSettings.voice && savedSettings.voiceDefaultApplied == true)
print("Timer, quick-time and voice-default checks passed")


// Trial usage is independent of saved history and is charged only once per completed session.
var trial = TrialLedger()
precondition(trial.remaining == 10 && trial.canStart(purchased: false))
var unfinished = Session(.preset(.basic)); unfinished.resume(start); unfinished.pause(at(2))
precondition(!trial.record(unfinished, at: at(2), purchased: false))
var unused = Session(.preset(.stopwatch))
precondition(!trial.record(unused, at: at(2), purchased: false))
var stopwatch = Session(.preset(.stopwatch)); stopwatch.resume(start); stopwatch.pause(at(2))
precondition(trial.record(stopwatch, at: at(2), purchased: false))
precondition(!trial.record(stopwatch, at: at(2), purchased: false))
precondition(trial.remaining == 9)
for i in 0..<9 {
    var routine = Session(.preset(.tabata)); routine.resume(start)
    precondition(!trial.record(routine, at: at(12), purchased: false))
    precondition(trial.record(routine, at: at(240), purchased: false))
    precondition(trial.remaining == 8 - i)
}
precondition(trial.remaining == 0 && !trial.canStart(purchased: false))
precondition(trial.canStart(purchased: true))
var after = Session(.preset(.basic)); after.resume(start)
precondition(!trial.record(after, at: at(300), purchased: true))
precondition(!trial.record(after, at: at(300), purchased: false))
let savedTrial = try JSONDecoder().decode(TrialLedger.self, from: JSONEncoder().encode(trial))
precondition(savedTrial == trial && savedTrial.merging(trial) == trial)
precondition(TrialLedger(completedIDs: [stopwatch.id, stopwatch.id]).remaining == 9)
var paidTrial = TrialLedger()
precondition(!paidTrial.record(after, at: at(300), purchased: true) && paidTrial.remaining == 10)
print("Ten-workout trial checks passed")

var reviews = ReviewProgress()
precondition(!reviews.record(unfinished, at: at(2)))
precondition(!reviews.record(unused, at: at(2)))
precondition(!reviews.record(stopwatch, at: at(2)))
precondition(!reviews.record(stopwatch, at: at(2)) && reviews.count == 1)
var milestones: [Int] = []
for index in 2...30 {
    var completed = Session(.preset(.tabata))
    completed.resume(start)
    if reviews.record(completed, at: at(240)) { milestones.append(index) }
    reviews = try JSONDecoder().decode(ReviewProgress.self, from: JSONEncoder().encode(reviews))
    precondition(!reviews.record(completed, at: at(240)))
}
precondition(milestones == [5, 25])
var upgraded = ReviewProgress(previousFreeWorkouts: 4)
precondition(upgraded.record(stopwatch, at: at(2)))
print("Workout review milestones, persistence and upgrade checks passed")
