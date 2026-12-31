import SwiftUI
import Combine

struct TimerScreen: View {
    @EnvironmentObject private var store: Store
    private let ticker = Timer.publish(every: 0.10, on: .main, in: .common).autoconnect()
    @State private var discard = false
    @State private var editing = false
    @State private var locked = false
    @State private var duration = false

    var body: some View {
        NavigationStack {
            Group {
                if let session = store.data.session {
                    timer(session)
                } else { Color.canvas }
            }
            .background(Color.canvas)
            .navigationTitle(store.data.session?.workout.name ?? "Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if let s = store.data.session, s.running || s.elapsed(store.now) > 0 { discard = true }
                        else { store.reset(close: true) }
                    } label: { Image(systemName: "chevron.left").bold() }.disabled(locked).accessibilityLabel("Close timer")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        store.data.options.sound.toggle()
                        if !store.options.sound { store.cues.stop() } else { store.cues.activate() }
                        store.sync()
                    } label: { Image(systemName: store.options.sound ? "speaker.wave.2.fill" : "speaker.slash.fill") }
                    .disabled(locked).accessibilityLabel(store.options.sound ? "Mute" : "Enable sound")
                    Button { locked.toggle() } label: { Image(systemName: locked ? "lock.fill" : "lock.open") }
                        .accessibilityLabel(locked ? "Unlock controls" : "Lock controls")
                }
            }
            .confirmationDialog("End this workout?", isPresented: $discard, titleVisibility: .visible) {
                Button("Save and finish") {
                    store.now = Date()
                    if var s = store.data.session { s.pause(store.now); store.finish(s, silent: true) }
                }
                Button("Discard workout", role: .destructive) { store.reset(close: true) }
                Button("Keep training", role: .cancel) {}
            }
            .sheet(isPresented: $editing) {
                if let s = store.data.session {
                    NavigationStack { Builder(workout: s.workout, editingTimer: true) }
                }
            }
            .sheet(isPresented: $duration) {
                if let s = store.data.session { DurationEditor(seconds: s.workout.work).presentationDetents([.medium]) }
            }
            .alert("Workout Timer Pro", isPresented: Binding(get: { store.message != nil && store.showingTimer }, set: { if !$0 { store.message = nil } })) {
                Button("OK") { store.message = nil }
            } message: { Text(store.message ?? "") }
        }.interactiveDismissDisabled()
        .onReceive(ticker) { _ in store.tick() }
    }

    private func timer(_ s: Session) -> some View {
        let t = store.now
        let elapsed = s.elapsed(t)
        let basic = s.workout.kind == .basic || s.stopwatch
        let idle = !s.running && elapsed == 0
        let phase = s.phase(t)
        let left = s.stopwatch ? elapsed : max(0, Double(phase?.end ?? 0) - elapsed)
        let progress = s.stopwatch ? elapsed.truncatingRemainder(dividingBy: 60) / 60 : left / Double(phase?.duration ?? 1)
        let colour: Color = basic ? .violet : (phase?.role == .work ? .coral : .teal)
        return ScrollView {
            VStack(spacing: 17) {
                if basic {
                    Picker("Timer mode", selection: Binding(get: { s.stopwatch }, set: { value in store.change(.preset(value ? .stopwatch : .basic)) })) {
                        Text("Count down").tag(false)
                        Text("Count up").tag(true)
                    }.pickerStyle(.segmented).disabled(!idle || locked)
                } else if let p = phase {
                    VStack(spacing: 10) {
                        if p.round > 0 {
                            Text("Round \(p.round) of \(s.workout.rounds)").font(.title2.bold())
                            if s.workout.sets > 1 { Text("Set \(p.set) of \(s.workout.sets)").foregroundStyle(.secondary) }
                            if s.workout.rounds <= 24 {
                                HStack(spacing: 4) {
                                    ForEach(1...s.workout.rounds, id: \.self) { n in
                                        RoundedRectangle(cornerRadius: 4).fill(n <= p.round ? colour : colour.opacity(0.12)).frame(height: 12)
                                    }
                                }.padding(.horizontal, 16)
                            } else {
                                ProgressView(value: Double(p.round), total: Double(s.workout.rounds)).tint(colour)
                            }
                        } else { Text(p.label).font(.title2.bold()) }
                    }
                }
                ZStack {
                    Circle().stroke(colour.opacity(0.16), lineWidth: 18)
                    Circle().trim(from: 0, to: CGFloat(min(1, max(0, progress))))
                        .stroke(AngularGradient(colors: [colour, basic ? .cyan : colour.opacity(0.8), colour], center: .center), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 8) {
                        Text(clockText(left, countUp: s.stopwatch))
                            .font(.system(size: 98, weight: .black, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.25)
                        if !basic, let p = phase {
                            Text(p.label.uppercased()).font(.headline.bold()).lineLimit(2).minimumScaleFactor(0.7)
                                .multilineTextAlignment(.center).foregroundStyle(.white)
                                .padding(.horizontal, 20).padding(.vertical, 7).background(colour, in: Capsule())
                        } else if basic && idle && !s.stopwatch {
                            Button("Set time") { duration = true }.font(.headline).disabled(locked)
                        } else if s.stopwatch {
                            Text(String(format: ".%01d", Int(elapsed * 10) % 10)).font(.title.bold()).monospacedDigit()
                        }
                    }.padding(.horizontal, 24)
                }.aspectRatio(1, contentMode: .fit).frame(maxWidth: 360).padding(12)
                if locked {
                    Label("Controls locked. Tap the lock to unlock.", systemImage: "lock.fill").font(.callout)
                } else {
                    if basic && !s.stopwatch {
                        HStack {
                            ForEach([-60, 60, 300], id: \.self) { delta in
                                Button((delta > 0 ? "+" : "") + "\(delta / 60) min") {
                                    store.now = Date()
                                    store.data.session?.adjust(delta, at: store.now); store.sync()
                                }.font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.brand.opacity(0.3)))
                            }
                        }
                    } else if !basic {
                        let next = s.index(t) + 1
                        HStack {
                            Circle().fill(.cyan).frame(width: 13)
                            if next < s.phases.count {
                                Text("Next: " + s.phases[next].label).lineLimit(1)
                                Spacer()
                                Text(clockText(Double(s.phases[next].duration)))
                            } else { Text("Final interval"); Spacer() }
                        }.font(.headline).padding(12).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    }
                    Action(title: s.running ? "Pause" : idle ? "Start" : "Resume", icon: s.running ? "pause.fill" : "play.fill", colour: colour) { store.toggle() }
                    HStack {
                        Action(title: "Reset", icon: "arrow.counterclockwise", colour: .brand, filled: false) { store.reset() }
                        if s.stopwatch {
                            Action(title: "Lap", icon: "flag", filled: false) {
                                store.data.session?.lap(Date()); store.persist()
                            }.disabled(!s.running).opacity(s.running ? 1 : 0.45)
                        } else if !basic {
                            if idle {
                                Action(title: "Edit", icon: "slider.horizontal.3", filled: false) { editing = true }
                            } else {
                                Action(title: "Skip", icon: "forward.end", filled: false) { store.skip() }
                            }
                        }
                    }
                    if !idle {
                        Button("Finish and save") {
                            store.now = Date()
                            var current = s
                            current.pause(store.now)
                            store.finish(current, silent: true)
                        }.frame(minHeight: 42).font(.headline)
                    }
                    if s.stopwatch {
                        ForEach(s.laps.indices.reversed(), id: \.self) { i in
                            HStack {
                                Text("Lap \(i+1)"); Spacer()
                                Text(String(format: "%.2f s", s.laps[i] - (i == 0 ? 0 : s.laps[i-1]))).monospacedDigit()
                            }
                        }
                    } else if !basic {
                        Text("Workout remaining  " + clockText(s.total - elapsed)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }.padding(20)
        }
    }
}

private struct DurationEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var minutes: Int
    @State private var remainder: Int
    init(seconds: Int) {
        _minutes = State(initialValue: seconds / 60)
        _remainder = State(initialValue: seconds % 60)
    }
    var body: some View {
        VStack {
            Text("Countdown").font(.title2.bold())
            HStack {
                Picker("Minutes", selection: $minutes) { ForEach(0...1440, id: \.self) { Text("\($0) min") } }
                Picker("Seconds", selection: $remainder) { ForEach(0...59, id: \.self) { Text("\($0) sec") } }
            }.pickerStyle(.wheel)
            Action(title: "Set time", icon: "checkmark") {
                var w = Workout.preset(.basic); w.work = minutes * 60 + remainder
                store.change(w); dismiss()
            }.disabled(minutes * 60 + remainder == 0 || minutes * 60 + remainder > 86400)
        }.padding()
    }
}
