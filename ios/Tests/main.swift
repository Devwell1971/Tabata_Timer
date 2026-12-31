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
precondition(custom.phases().map(\.label) == ["Warm up","A","Rest","B","Set break","C","Rest","A","Cool down"])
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
print("Timer checks passed")
