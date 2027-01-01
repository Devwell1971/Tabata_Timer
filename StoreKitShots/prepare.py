"""Route an isolated Simulator copy to seven existing screens using sample workouts."""
import sys,shutil
from pathlib import Path
src, dest=map(Path,sys.argv[1:])
assert not dest.exists()
assert 'MARKETING_VERSION = 1.04;' in (src/'WorkoutTimerPro.xcodeproj/project.pbxproj').read_text()
assert 'CURRENT_PROJECT_VERSION = 9;' in (src/'WorkoutTimerPro.xcodeproj/project.pbxproj').read_text()
shutil.copytree(src,dest,ignore=shutil.ignore_patterns('xcuserdata','DerivedData','build','.git'))
def replace(file,old,new):
    p=dest/'App'/file
    s=p.read_text()
    assert s.count(old)==1,old
    p.write_text(s.replace(old,new))
replace('Main.swift','@main\nstruct WorkoutTimerProApp', '''#if !targetEnvironment(simulator)
#error("This working copy can only run on a simulator")
#endif
private let shot = ProcessInfo.processInfo.environment["WTP_FRAME"] ?? ""

@main
struct WorkoutTimerProApp''')
replace('Main.swift','@State private var selectedTab: Tab = .home','''@State private var selectedTab: Tab = shot == "07" ? .stats : shot == "06" ? .settings : shot == "05" ? .workouts : .home''')
replace('Main.swift','NavigationStack { LibraryView() }','''NavigationStack {
                LibraryView().navigationDestination(isPresented: .constant(shot == "05")) {
                    Builder(workout: .preset(.circuit))
                }
            }''')
replace('Main.swift','@State private var editor: QuickTimeRequest?', '''@State private var editor: QuickTimeRequest? = shot == "03" ? QuickTimeRequest(workout: Workout.defaultQuickTimes[1], existing: true) : nil''')
replace('Store.swift','        showingTimer = data.session != nil','''        // Isolated test data. No changes to the release app's views.
        let frame = ProcessInfo.processInfo.environment["WTP_FRAME"] ?? ""
        data = TrainingData()
        data.options.theme = ["02", "04", "07"].contains(frame) ? "Dark" : "Light"
        data.options.live = false
        if frame == "02" || frame == "04" {
            var session = Session(frame == "02" ? Workout.defaultQuickTimes[1] : .preset(.basic))
            if frame == "02" {
                session.resume(now.addingTimeInterval(-66))
            }
            data.session = session
        }
        if frame == "07" {
            let kinds: [Kind] = [.circuit, .hiit, .tabata, .emom, .run]
            for (index, days) in [0, 1, 3, 4, 6].enumerated() {
                let w = Workout.preset(kinds[index])
                let when = Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now
                data.history.append(ResultEntry(id: UUID(), date: when, workout: w, duration: Double(w.total), laps: []))
            }
        }
        showingTimer = data.session != nil''')
replace('Store.swift','    func tick(silent: Bool = false) {','''    func tick(silent: Bool = false) {
        if ProcessInfo.processInfo.environment["WTP_FRAME"] == "02" { return }''')
