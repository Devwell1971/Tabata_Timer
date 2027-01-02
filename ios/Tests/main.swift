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
// v1.04 voice coach: qualifying work/rest boundaries, not view or wall-clock ticks.
for rest in [9, 10, 19, 20, 60] {
    var plan = Workout.preset(.tabata)
    plan.work = 10; plan.rounds = 2; plan.rest = rest
    var run = Session(plan); run.resume(start)
    let threshold = Double(10 + rest - 6)
    precondition(run.readyToWorkDue(from: at(threshold - 0.1), to: at(threshold)) == (rest >= 10))
    precondition(!run.readyToWorkDue(from: at(threshold), to: at(threshold + 0.2)))
    precondition(!run.readyToWorkDue(from: at(threshold - 0.1), to: at(threshold + 1.2)))
    let finalStart = Double(20 + rest)
    precondition(!run.isFinalCelebrationRest(at: at(10)))
    precondition(run.isFinalCelebrationRest(at: at(finalStart)) == (rest >= 20))
    precondition(!run.readyToWorkDue(from: at(finalStart + Double(rest) - 6.1),
                                    to: at(finalStart + Double(rest) - 6)))
    precondition(!run.isFinalCelebrationRest(at: at(Double(plan.total))))
}
var coachSets = Workout.preset(.tabata)
coachSets.work = 10; coachSets.rest = 0; coachSets.rounds = 1
coachSets.sets = 2; coachSets.recovery = 20; coachSets.cooldown = 20
var between = Session(coachSets); between.resume(start)
precondition(between.readyToWorkDue(from: at(23.9), to: at(24)))
precondition(!between.isFinalCelebrationRest(at: at(10)))
precondition(!between.isFinalCelebrationRest(at: at(40))) // Cooldown is not rest.
between.pause(at(23))
precondition(!between.readyToWorkDue(from: at(23), to: at(50)))
between.resume(at(60))
precondition(between.readyToWorkDue(from: at(60.9), to: at(61)))
between.skip(at(62))
precondition(!between.readyToWorkDue(from: at(61), to: at(62)))
var finalCool = Workout.preset(.tabata)
finalCool.work = 10; finalCool.rounds = 1; finalCool.rest = 20; finalCool.cooldown = 5
var cooling = Session(finalCool); cooling.resume(start)
precondition(cooling.isFinalCelebrationRest(at: at(10)))
precondition(!cooling.isFinalCelebrationRest(at: at(30)))
finalCool.finalRest = false
var noRest = Session(finalCool); noRest.resume(start)
precondition(!noRest.isFinalCelebrationRest(at: at(10)))

// v1.04: each standard timer retains a full independent configuration.
var remembered = TimerDefaults()
for kind in Kind.allCases {
    precondition(remembered.workout(for: kind).total == Workout.preset(kind).total)
}
var twoMinutes = Workout.preset(.basic)
twoMinutes.setField(.countdown, value: 120)
remembered.remember(twoMinutes)
var lastTabata = Workout.preset(.tabata)
lastTabata.setField(.work, value: 35)
lastTabata.setField(.rest, value: 15)
lastTabata.setField(.rounds, value: 5)
lastTabata.sets = 2; lastTabata.recovery = 30
lastTabata.warmup = 50; lastTabata.cooldown = 20; lastTabata.exercises = "A, B"
lastTabata.favourite = true; lastTabata.name = "Named test"
remembered.remember(lastTabata)
// Check independence for every remaining standard kind, not just the two common timers.
var everyKind = TimerDefaults()
for (index, kind) in Kind.allCases.enumerated() {
    var configured = Workout.preset(kind)
    configured.setField(kind == .basic ? .countdown : .work, value: 21 + index)
    configured.setField(.rounds, value: 2 + index)
    everyKind.remember(configured)
}
let allReloaded = try JSONDecoder().decode(TimerDefaults.self, from: JSONEncoder().encode(everyKind))
for (index, kind) in Kind.allCases.enumerated() {
    precondition(allReloaded.workout(for: kind).work == 21 + index)
    precondition(allReloaded.workout(for: kind).rounds == 2 + index)
}
let relaunched = try JSONDecoder().decode(TimerDefaults.self, from: JSONEncoder().encode(remembered))
let tabataAgain = relaunched.workout(for: .tabata)
precondition(tabataAgain.work == 35 && tabataAgain.rest == 15 && tabataAgain.rounds == 5)
precondition(tabataAgain.sets == 2 && tabataAgain.recovery == 30 && tabataAgain.warmup == 50)
precondition(tabataAgain.cooldown == 20 && tabataAgain.exercises == "A, B" && tabataAgain.finalRest)
precondition(tabataAgain.name == "Tabata" && !tabataAgain.favourite && tabataAgain.id != lastTabata.id)
precondition(relaunched.workout(for: .basic).work == 120 && relaunched.workout(for: .hiit).work == 40)
precondition(relaunched.workout(for: .stopwatch).kind == .stopwatch)
var temporary = Session(relaunched.workout(for: .basic), remembersStandardSettings: true)
temporary.resume(start); temporary.adjust(15, at: at(20))
precondition(temporary.total == 135 && relaunched.workout(for: .basic).work == 120)
let restoredStandard = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(temporary))
precondition(restoredStandard.remembersStandardSettings == true && restoredStandard.id == temporary.id)
var legacySession = try JSONSerialization.jsonObject(with: JSONEncoder().encode(temporary)) as! [String: Any]
legacySession.removeValue(forKey: "remembersStandardSettings")
let legacyRestored = try JSONDecoder().decode(Session.self, from: JSONSerialization.data(withJSONObject: legacySession))
precondition(legacyRestored.remembersStandardSettings == nil && legacyRestored.id == temporary.id)
precondition(legacyRestored.elapsed(at(20)) == temporary.elapsed(at(20)))
precondition(Workout.defaultQuickTimes[0].work == 30)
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
precondition(settings.backgroundAlertPrompted == nil)
settings.backgroundAlertPrompted = true
settings.alerts = false
let optedOut = try JSONDecoder().decode(Options.self, from: JSONEncoder().encode(settings))
precondition(optedOut.backgroundAlertPrompted == true && !optedOut.alerts)
// Background deadlines are absolute and need no on-screen view or running Swift timer.
var background = Session(.preset(.tabata))
background.resume(start)
precondition(background.pendingBoundaries(at(18)).first == 0)
precondition(background.boundary(background.phases[0].end) == at(20))
precondition(background.index(at(31)) == 2)
background.pause(at(35))
precondition(background.pendingBoundaries(at(120)).isEmpty)
background.resume(at(120))
precondition(background.boundary(background.phases[2].end) == at(135))
print("Timer, quick-time, background deadlines and preference migration checks passed")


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

// Width and height are the available points after system insets, not model IDs.
func layout(_ width: CGFloat, _ height: CGFloat, phone: Bool = true,
            short: Bool = false, inner: Bool = false, fold: Bool = false) -> TimerLayout {
    TimerLayout.choose(size: CGSize(width: width, height: height), compactHeight: short,
                       phone: phone, innerDisplay: inner, activeDivision: fold)
}
for width: CGFloat in [320, 360, 375, 390, 402, 430, 440] {
    precondition(layout(width, 568) == .stacked)
    precondition(layout(700, width, short: true) == .clockOnly)
}
precondition(layout(558, 780, inner: true) == .columns)
precondition(layout(780, 558, inner: true) == .columns)
precondition(layout(558, 780, inner: true, fold: true) == .folded)
precondition(layout(780, 558, short: true, inner: true, fold: true) == .folded)
precondition(layout(370, 565, inner: true) == .stacked)
precondition(layout(744, 1040, phone: false) == .columns)
precondition(layout(1194, 792, phone: false) == .columns)
precondition(layout(460, 320, phone: false, short: true) == .stacked)
precondition(layout(700, 320, phone: false, short: true) == .columns)
for width in stride(from: 240, through: 1400, by: 20) {
    for height in stride(from: 220, through: 1250, by: 30) {
        let box = CGSize(width: width, height: height)
        for separate in [false, true] {
            for isBasic in [false, true] {
                let d = TimerLayout.dialSize(in: box, separate: separate, basic: isBasic)
                precondition(d > 0 && d <= box.width - 32)
                if separate { precondition(d <= box.height - 32) }
            }
        }
    }
}

var moving = Session(.preset(.tabata))
let sameID = moving.id
moving.resume(start)
let deadline = moving.boundary(240)
var oneTrial = TrialLedger()
for second in 0..<240 {
    let mode = second % 4
    let selected = layout(mode == 0 ? 390 : 755, mode == 0 ? 770 : 540,
                          short: mode == 3, inner: mode == 1 || mode == 2, fold: mode == 2)
    precondition(selected == [TimerLayout.stacked, .columns, .folded, .clockOnly][mode])
    let date = at(Double(second))
    precondition(moving.id == sameID && moving.boundary(240) == deadline)
    precondition(moving.elapsed(date) == Double(second))
    precondition(!oneTrial.record(moving, at: date, purchased: false))
}
precondition(oneTrial.record(moving, at: at(240), purchased: false))
precondition(!oneTrial.record(moving, at: at(241), purchased: false) && oneTrial.remaining == 9)
print("Window layout policy, dial bounds, session deadline and trial checks passed")
