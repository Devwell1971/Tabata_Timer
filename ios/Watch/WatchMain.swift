import SwiftUI
import Combine

private let watchBrand = Color(red: 0.69, green: 0.54, blue: 1)
private let watchWork = Color(red: 1, green: 0.34, blue: 0.34)
private let watchRest = Color(red: 0.19, green: 0.84, blue: 0.71)

@main
struct WorkoutTimerWatchApp: App {
    @StateObject private var store = WatchStore()
    @Environment(\.scenePhase) private var phase
    private let ticker = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

    var body: some Scene {
        WindowGroup {
            WatchRoot()
                .environmentObject(store)
                .onAppear { store.foreground(phase == .active) }
                .onChange(of: phase) { _, value in store.foreground(value == .active) }
                .onReceive(ticker) { _ in if phase == .active { store.tick() } }
        }
    }
}

struct WatchRoot: View {
    @EnvironmentObject private var store: WatchStore
    var body: some View {
        Group {
            if let session = store.session {
                WatchTimer(session: session)
            } else if let entry = store.completed {
                WatchComplete(entry: entry)
            } else {
                NavigationStack { WatchHome() }
            }
        }
        .alert("Workout Timer Pro", isPresented: Binding(
            get: { store.notice != nil },
            set: { if !$0 { store.notice = nil } }
        )) { Button("OK", role: .cancel) { store.notice = nil } }
        message: { Text(store.notice ?? "") }
    }
}

struct WatchHome: View {
    @EnvironmentObject private var store: WatchStore
    var body: some View {
        List {
            Section {
                ForEach(Kind.allCases) { kind in
                    NavigationLink {
                        WatchSetup(workout: store.data.defaults.workout(for: kind))
                    } label: {
                        Label(kind.rawValue, systemImage: kind.symbol)
                            .foregroundStyle(kind == .tabata ? watchWork : watchBrand)
                            .font(.system(.body, design: .rounded).weight(.semibold))
                    }
                }
            }
            Section {
                NavigationLink { WatchHistory() } label: { Label("History", systemImage: "clock.arrow.circlepath") }
                NavigationLink { WatchSettings() } label: { Label("Settings", systemImage: "gearshape") }
                NavigationLink { WatchAccess() } label: {
                    Label(store.purchased ? "Lifetime Pro" : "Go Pro", systemImage: store.purchased ? "checkmark.seal.fill" : "sparkles")
                        .foregroundStyle(store.purchased ? .green : watchBrand)
                }
            }
        }
        .navigationTitle("Workout Timer")
        .listStyle(.plain)
    }
}

struct WatchSetup: View {
    @EnvironmentObject private var store: WatchStore
    @State var workout: Workout
    @State private var showAccess = false
    init(workout: Workout) { _workout = State(initialValue: workout) }
    private func field(_ title: String, _ field: TimerField) -> some View {
        NavigationLink {
            WatchNumberEditor(title: title, initial: field.value(in: workout), limits: field.limits(in: workout),
                              time: field != .rounds) { value in
                workout.setField(field, value: value)
                store.remember(workout)
            }
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(field == .rounds ? "\(field.value(in: workout))" : clockText(Double(field.value(in: workout))))
                    .foregroundStyle(watchBrand).monospacedDigit()
            }
        }
    }
    private func extra(_ title: String, _ path: WritableKeyPath<Workout, Int>, limit: ClosedRange<Int>, time: Bool = true) -> some View {
        NavigationLink {
            WatchNumberEditor(title: title, initial: workout[keyPath: path], limits: limit, time: time) { value in
                workout[keyPath: path] = value
                store.remember(workout)
            }
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(time ? clockText(Double(workout[keyPath: path])) : "\(workout[keyPath: path])")
                    .foregroundStyle(watchBrand).monospacedDigit()
            }
        }
    }
    var body: some View {
        List {
            Section {
                Button {
                    if store.canStart {
                        store.prepare(workout)
                        store.toggle()
                    } else { showAccess = true }
                } label: {
                    Label("Start", systemImage: "play.fill").frame(maxWidth: .infinity)
                }.tint(watchBrand).disabled(!store.entitlementChecked)
                if !store.purchased, store.entitlementChecked {
                    Text("\(store.remaining) free workouts left").font(.caption2).foregroundStyle(.secondary)
                }
            }
            if workout.kind == .basic {
                Section { field("Time", .countdown) }
            } else if workout.kind != .stopwatch {
                Section {
                    field(workout.kind == .run ? "Run" : "Work", .work)
                    if workout.kind != .amrap {
                        field(workout.kind == .run ? "Walk" : "Rest", .rest)
                        field("Rounds", .rounds)
                    }
                    if workout.kind != .emom && workout.kind != .amrap {
                        extra("Sets", \.sets, limit: 1...20, time: false)
                        if workout.sets > 1 { extra("Set rest", \.recovery, limit: 0...3600) }
                    }
                    extra("Warm up", \.warmup, limit: 0...3600)
                    extra("Cool down", \.cooldown, limit: 0...3600)
                    if workout.kind != .amrap {
                        Toggle("Final rest", isOn: Binding(get: { workout.finalRest }, set: {
                            workout.finalRest = $0
                            store.remember(workout)
                        }))
                    }
                    if workout.kind == .circuit || workout.kind == .custom {
                        TextField("Exercises (comma-separated)", text: Binding(get: { workout.exercises }, set: {
                            workout.exercises = $0
                            store.remember(workout)
                        }))
                    }
                }
                Text("Total \(clockText(Double(workout.total)))").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(workout.kind.rawValue)
        .sheet(isPresented: $showAccess) { NavigationStack { WatchAccess() } }
    }
}

struct WatchNumberEditor: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let limits: ClosedRange<Int>
    let time: Bool
    let apply: (Int) -> Void
    @State private var value: Double
    init(title: String, initial: Int, limits: ClosedRange<Int>, time: Bool, apply: @escaping (Int) -> Void) {
        self.title = title
        self.limits = limits
        self.time = time
        self.apply = apply
        _value = State(initialValue: Double(initial))
    }
    private func change(_ amount: Int) {
        value = Double(min(limits.upperBound, max(limits.lowerBound, Int(value) + amount)))
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(time ? clockText(value) : "\(Int(value))")
                    .font(.system(size: 36, weight: .bold, design: .rounded)).monospacedDigit()
                    .minimumScaleFactor(0.5).lineLimit(1)
                    .foregroundStyle(watchBrand)
                    .focusable()
                    .digitalCrownRotation($value, from: Double(limits.lowerBound), through: Double(limits.upperBound),
                                          by: 1, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
                    .accessibilityLabel(title).accessibilityValue(time ? clockText(value) : "\(Int(value))")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: change(1)
                        case .decrement: change(-1)
                        @unknown default: break
                        }
                    }
                HStack {
                    Button("−1") { change(-1) }
                    Button("+1") { change(1) }
                }
                if time {
                    HStack {
                        Button("−15") { change(-15) }
                        Button("+15") { change(15) }
                    }
                    HStack {
                        Button("−60") { change(-60) }
                        Button("+60") { change(60) }
                    }
                }
                Button("Done") { apply(Int(value)); dismiss() }.tint(watchBrand)
            }.padding(.horizontal, 2)
        }
        .navigationTitle(title)
    }
}

struct WatchTimer: View {
    @EnvironmentObject private var store: WatchStore
    let session: Session
    @State private var confirmReset = false
    @State private var confirmClose = false
    @State private var showAccess = false
    init(session: Session) { self.session = session }
    private var phase: Phase? { session.phase(store.now) }
    private var elapsed: Double { session.elapsed(store.now) }
    private var remaining: Double { session.stopwatch ? elapsed : max(0, Double(phase?.end ?? 0) - elapsed) }
    private var colour: Color {
        if session.workout.isBasicMode { return watchBrand }
        return phase?.role == .work ? watchWork : watchRest
    }
    private var progress: Double {
        if session.stopwatch { return (elapsed.truncatingRemainder(dividingBy: 60)) / 60 }
        return min(1, max(0, remaining / Double(max(1, phase?.duration ?? 1))))
    }
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 5) {
                    HStack {
                        Text(session.workout.kind.rawValue)
                            .font(.caption2.weight(.semibold)).foregroundStyle(watchBrand).lineLimit(1)
                        Spacer()
                        Button { confirmClose = true } label: { Image(systemName: "xmark.circle") }
                            .buttonStyle(.plain).accessibilityLabel("Close workout")
                    }.padding(.horizontal, 5)
                    let diameter = max(88, min(geometry.size.width - 14, geometry.size.height - 83, 155))
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.12), lineWidth: 7)
                        Circle().trim(from: 0, to: progress)
                            .stroke(colour, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 2) {
                            Text(session.stopwatch ? "STOPWATCH" : (phase?.label ?? "Work").uppercased())
                                .foregroundStyle(colour)
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .lineLimit(1).minimumScaleFactor(0.55)
                            Text(clockText(remaining, countUp: session.stopwatch))
                                .font(.system(size: diameter * 0.29, weight: .bold, design: .rounded))
                                .foregroundStyle(.white).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                                .accessibilityLabel(clockText(remaining, countUp: session.stopwatch))
                            if let p = phase, !session.workout.isBasicMode, p.round > 0 {
                                Text("Round \(p.round)/\(session.workout.rounds)")
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            } else if session.stopwatch {
                                Text("\(session.laps.count) laps").font(.caption2).foregroundStyle(.secondary)
                            }
                            if !session.running {
                                Text(elapsed == 0 ? "Ready" : "Paused")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }.padding(12)
                    }
                    .frame(width: diameter, height: diameter)
                    .accessibilityElement(children: .combine)
                    HStack(spacing: 5) {
                        Button { confirmReset = true } label: {
                            Image(systemName: "arrow.counterclockwise").frame(maxWidth: .infinity, minHeight: 35)
                        }.accessibilityLabel("Reset").disabled(elapsed == 0 && !session.running)
                        Button {
                            if !session.running && elapsed == 0 && !store.canStart { showAccess = true }
                            else { store.toggle() }
                        } label: {
                            Image(systemName: session.running ? "pause.fill" : "play.fill")
                                .frame(maxWidth: .infinity, minHeight: 35)
                        }.tint(watchBrand).accessibilityLabel(session.running ? "Pause" : elapsed == 0 ? "Start" : "Resume")
                        Button {
                            if session.stopwatch { store.lap() } else { store.skip() }
                        } label: {
                            Image(systemName: session.stopwatch ? "flag.fill" : "forward.end.fill")
                                .frame(maxWidth: .infinity, minHeight: 35)
                        }.accessibilityLabel(session.stopwatch ? "Lap" : "Skip").disabled(!session.running)
                    }.buttonStyle(.bordered)
                    if session.stopwatch {
                        Button("Finish & save") { store.finish() }.font(.caption).disabled(elapsed == 0)
                    }
                }.padding(.horizontal, 2)
                    .frame(maxWidth: .infinity)
            }
        }
        .confirmationDialog("Reset this workout?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { store.reset() }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Close workout?", isPresented: $confirmClose) {
            Button("Discard", role: .destructive) { store.reset(close: true) }
            if elapsed > 0 { Button("Save & finish") { store.finish(early: true) } }
            Button("Keep workout", role: .cancel) {}
        }
        .sheet(isPresented: $showAccess) { NavigationStack { WatchAccess() } }
    }
}

struct WatchComplete: View {
    @EnvironmentObject private var store: WatchStore
    let entry: WatchHistoryEntry
    init(entry: WatchHistoryEntry) { self.entry = entry }
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 42)).foregroundStyle(watchRest)
                Text("Great work!").font(.headline)
                Text(clockText(entry.trained, countUp: true)).font(.title2.monospacedDigit())
                Text(entry.workout.kind.rawValue).foregroundStyle(.secondary).font(.caption2)
                Button("Done") { store.acknowledgeCompletion() }.tint(watchBrand)
            }
        }
    }
}

struct WatchHistory: View {
    @EnvironmentObject private var store: WatchStore
    var body: some View {
        List {
            if store.data.history.isEmpty { Text("No completed workouts yet.").foregroundStyle(.secondary) }
            ForEach(store.data.history) { entry in
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.workout.kind.rawValue).font(.headline)
                    Text(clockText(entry.trained, countUp: true)).monospacedDigit().foregroundStyle(watchBrand)
                    Text(entry.date.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(.secondary)
                    if !entry.laps.isEmpty { Text("\(entry.laps.count) laps").font(.caption2) }
                }
            }.onDelete(perform: store.deleteHistory)
        }.navigationTitle("History")
    }
}

struct WatchSettings: View {
    @EnvironmentObject private var store: WatchStore
    private func option(_ key: WritableKeyPath<Options, Bool>) -> Binding<Bool> {
        Binding(get: { store.data.options[keyPath: key] }, set: { store.setOption(key, $0) })
    }
    var body: some View {
        List {
            Section {
                Toggle("Haptics", isOn: option(\.haptics))
                Toggle("Voice coach", isOn: option(\.voice))
                Toggle("Alert sounds", isOn: option(\.sound))
                Toggle("Wrist-down alerts", isOn: Binding(get: { store.data.options.alerts }, set: {
                    if $0 { Task { await store.requestAlerts() } }
                    else { store.setOption(\.alerts, false) }
                }))
                Text("When the Watch sleeps, system alerts depend on notification settings, Focus and permissions.").font(.caption2).foregroundStyle(.secondary)
            }
            Section {
                NavigationLink("Lifetime Pro") { WatchAccess() }
                NavigationLink("What's new") {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("1.04 · Apple Watch").font(.headline)
                            Text("Train without your iPhone. The progress-ring timer, all standard timers, local settings, history and wrist alerts are available directly on your Watch.")
                        }
                    }.navigationTitle("What's new")
                }
                NavigationLink("Privacy") {
                    ScrollView { Text("Settings, session and history stay on this Watch. No app account, tracking, HealthKit or workout server. Apple handles optional purchases. Notifications may show your timer state; disable them in Settings. The free-workout ledger is separate from deletable history.") }.navigationTitle("Privacy")
                }
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.04") · Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "12")")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }.navigationTitle("Settings")
    }
}

struct WatchAccess: View {
    @EnvironmentObject private var store: WatchStore
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if !store.entitlementChecked {
                    ProgressView("Checking…")
                } else if store.purchased {
                    Label("Lifetime Pro", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    Text("Unlimited workouts")
                } else {
                    Text("\(store.remaining) free workouts left").font(.headline)
                    Text("Pay once. No subscription.").font(.caption2).foregroundStyle(.secondary)
                    Button(store.product.map { "Unlock · " + $0.displayPrice } ?? "Unlock Lifetime Pro") {
                        Task { await store.buy() }
                    }.tint(watchBrand).disabled(store.busy)
                }
                Button("Restore purchases") { Task { await store.restore() } }.disabled(store.busy)
                if store.busy { ProgressView() }
                Text("One purchase for iPhone and Watch on the same Apple Account. The free allowance and workout data are stored on each device.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }.navigationTitle("Lifetime Pro")
    }
}
