import SwiftUI
import Combine

struct TimerScreen: View {
    @EnvironmentObject private var store: Store
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    private let ticker = Timer.publish(every: 0.10, on: .main, in: .common).autoconnect()
    @State private var discard = false
    @State private var editing = false
    @State private var locked = false
    @State private var numericField: TimerField?
    @State private var quickEditor: QuickTimeRequest?

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let regions = WindowRegions(geometry)
                let layout = TimerLayout.choose(
                    size: geometry.size, compactHeight: verticalSizeClass == .compact,
                    phone: UIDevice.current.userInterfaceIdiom == .phone,
                    innerDisplay: regions.innerDisplay, activeDivision: regions.folded
                )
                Group {
                    if let session = store.data.session {
                        presentation(session, layout: layout, size: geometry.size)
                    } else { Color.canvas }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.canvas)
                .toolbar(layout == .clockOnly ? .hidden : .visible, for: .navigationBar)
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
            .sheet(item: $numericField) { field in
                if let s = store.data.session {
                    NumericTimerEditor(field: field, workout: s.workout) { value in
                        var workout = s.workout
                        workout.setField(field, value: value)
                        store.change(workout)
                    }
                }
            }
            .sheet(item: $quickEditor) { request in
                NavigationStack { QuickTimeEditor(request: request) }
            }
            .sheet(isPresented: Binding(get: { store.showingUpgrade && store.showingTimer }, set: { if !$0 { store.showingUpgrade = false } })) {
                LifetimeUpgradeView().environmentObject(store).tint(.brand)
            }
            .alert("Workout Timer Pro", isPresented: Binding(get: { store.message != nil && store.showingTimer }, set: { if !$0 { store.message = nil } })) {
                Button("OK") { store.message = nil }
            } message: { Text(store.message ?? "") }
        }.interactiveDismissDisabled()
        .onReceive(ticker) { _ in
            DispatchQueue.main.async { store.tick() }
        }
    }

    private func landscape(_ s: Session) -> some View {
        let elapsed = s.elapsed(store.now)
        let phase = s.phase(store.now)
        let left = s.stopwatch ? elapsed : max(0, Double(phase?.end ?? 0) - elapsed)
        let basic = s.workout.isBasicMode
        let tint: Color = basic ? .brand : phase?.role == .work ? .coral : .teal
        let status = !s.running ? (elapsed == 0 ? "Ready" : "Paused") : (basic ? "Running" : (phase?.label ?? "Complete"))
        return GeometryReader { proxy in
            VStack(spacing: 8) {
                Text(status.uppercased()).font(.system(size: min(42, proxy.size.height * 0.09), weight: .black, design: .rounded))
                    .tracking(2).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.4)
                Text(clockText(left, countUp: s.stopwatch))
                    .font(.system(size: proxy.size.height * 0.54, weight: .black, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.15)
                    .frame(maxWidth: .infinity)
                if !basic, let phase, phase.round > 0 {
                    Text("Round \(phase.round) of \(s.workout.rounds)" + (s.workout.sets > 1 ? " · Set \(phase.set) of \(s.workout.sets)" : ""))
                        .font(.title2.bold()).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.4)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.horizontal, 12)
        }.accessibilityElement(children: .combine)
    }

    // Keep the state, modals and single clock subscription above every layout.
    @ViewBuilder
    private func presentation(_ s: Session, layout: TimerLayout, size: CGSize) -> some View {
        switch layout {
        case .clockOnly:
            landscape(s)
        case .stacked:
            stacked(s, size: size)
        case .columns:
            HStack(spacing: 0) {
                clockPane(s)
                Divider()
                controlPane(s)
            }
        case .folded:
            #if compiler(>=6.4) && !WTP_SDK_27_0
            if #available(iOS 27.1, *) {
                // The system positions primary above secondary in tabletop
                // and on the leading side when the fold runs vertically.
                ArrangementView {
                    clockPane(s)
                } secondary: {
                    controlPane(s)
                }
                .arrangementViewStyle(.split)
            } else {
                stacked(s, size: size)
            }
            #else
            stacked(s, size: size)
            #endif
        }
    }

    private func stacked(_ s: Session, size: CGSize) -> some View {
        let small = size.height < 700 || size.width < 360
        let d = TimerLayout.dialSize(in: size, separate: false, basic: s.workout.isBasicMode)
        return ScrollView {
            VStack(spacing: small ? 10 : 16) {
                setup(s)
                dial(s, diameter: d)
                controls(s)
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, small ? 10 : 16)
            .padding(.vertical, small ? 8 : 16)
            .frame(maxWidth: .infinity)
        }
    }

    private func clockPane(_ s: Session) -> some View {
        GeometryReader { proxy in
            let d = TimerLayout.dialSize(in: proxy.size, separate: true, basic: s.workout.isBasicMode)
            Group {
                if d < 210 {
                    landscape(s)
                } else {
                    dial(s, diameter: d)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func controlPane(_ s: Session) -> some View {
        GeometryReader { proxy in
            let inset: CGFloat = proxy.size.width < 340 ? 10 : 20
            ScrollView {
                VStack(spacing: proxy.size.height < 430 ? 10 : 18) {
                    setup(s)
                    controls(s)
                }
                .frame(maxWidth: 508)
                .padding(.horizontal, inset)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tint(_ s: Session) -> Color {
        s.workout.isBasicMode ? .violet : (s.phase(store.now)?.role == .work ? .coral : .teal)
    }

    private func dial(_ s: Session, diameter: CGFloat) -> some View {
        let elapsed = s.elapsed(store.now)
        let idle = !s.running && elapsed == 0
        let phase = s.phase(store.now)
        let left = s.stopwatch ? elapsed : max(0, Double(phase?.end ?? 0) - elapsed)
        let progress = s.stopwatch ? elapsed.truncatingRemainder(dividingBy: 60) / 60 : left / Double(phase?.duration ?? 1)
        let colour = tint(s)
        let basic = s.workout.isBasicMode
        let line = min(24, diameter * 0.052)
        let ring = max(0, diameter - line)
        let editable = idle && !locked && !s.stopwatch
        let caption = basic ? (s.running ? "Running" : idle ? "Ready" : "Paused") : (phase?.label ?? "Complete")
        return ZStack {
            Circle().stroke(colour.opacity(0.16), lineWidth: line)
            Circle().trim(from: 0, to: CGFloat(min(1, max(0, progress))))
                .stroke(AngularGradient(colors: [colour, basic ? .cyan : colour.opacity(0.8), colour], center: .center),
                        style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: diameter * 0.018) {
                Text(clockText(left, countUp: s.stopwatch))
                    .font(.system(size: diameter * 0.29, weight: .black, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.25)
                    .accessibilityIdentifier("timer.clock")
                if s.stopwatch {
                    Text(String(format: ".%01d", Int(elapsed * 10) % 10))
                        .font(.system(size: diameter * 0.084, weight: .bold)).monospacedDigit()
                } else if !basic || !editable {
                    Text(caption.uppercased())
                        .font(.system(size: min(30, diameter * 0.065), weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.55).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(colour, in: Capsule())
                        .frame(maxWidth: diameter * 0.60)
                }
                if editable {
                    Label("Tap to edit", systemImage: "pencil")
                        .font(.system(size: min(21, diameter * 0.05), weight: .bold))
                        .foregroundStyle(.secondary)
                }
            }.frame(width: diameter * 0.79)
        }
        .frame(width: ring, height: ring)
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .combine)
        .overlay {
            if editable {
                Button { numericField = basic ? .countdown : .work } label: {
                    Circle().fill(Color.clear).contentShape(Circle())
                }.buttonStyle(.plain).accessibilityLabel(basic ? "Edit countdown time" : "Edit work time")
            }
        }
    }

    @ViewBuilder
    private func setup(_ s: Session) -> some View {
        let basic = s.workout.isBasicMode
        let idle = !s.running && s.elapsed(store.now) == 0
        let phase = s.phase(store.now)
        let colour = tint(s)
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
        if !basic {
            let fields = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            fields {
                IntervalBox(label: s.workout.kind == .run ? "Run" : "Work", value: clockText(Double(s.workout.work)), tint: .coral, editable: idle && !locked) { numericField = .work }
                IntervalBox(label: s.workout.kind == .run ? "Walk" : "Rest", value: clockText(Double(s.workout.rest)), tint: .teal, editable: idle && !locked) { numericField = .rest }
                IntervalBox(label: "Rounds", value: String(s.workout.rounds), tint: .brand, editable: idle && !locked) { numericField = .rounds }
            }
        }
    }

    @ViewBuilder
    private func controls(_ s: Session) -> some View {
        let t = store.now
        let elapsed = s.elapsed(t)
        let basic = s.workout.isBasicMode
        let idle = !s.running && elapsed == 0
        let colour = tint(s)
        if locked {
            Label("Controls locked. Tap the lock to unlock.", systemImage: "lock.fill").font(.callout)
        } else {
            if basic && !s.stopwatch {
                HStack(spacing: 8) {
                    adjustment(-15)
                    if idle {
                        Button { numericField = .countdown } label: {
                            Text("Set time").font(.headline)
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.brand, lineWidth: 1.4))
                        }.buttonStyle(.plain).foregroundStyle(Color.brand)
                    }
                    adjustment(15)
                }
            } else if !basic {
                let next = s.index(t) + 1
                HStack {
                    Circle().fill(.cyan).frame(width: 13, height: 13)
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
            if idle {
                Button { quickEditor = .new(from: s.workout) } label: {
                    Label("Save quick time", systemImage: "plus").font(.headline)
                }.frame(minHeight: 44)
            }
            if !idle {
                Button("Finish and save") {
                    store.now = Date()
                    var current = s
                    current.pause(store.now)
                    store.finish(current, silent: true)
                }.frame(minHeight: 44).font(.headline)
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
    }

    private func adjustment(_ delta: Int) -> some View {
        Button(delta > 0 ? "+15s" : "−15s") {
            store.now = Date()
            store.data.session?.adjust(delta, at: store.now); store.sync()
        }.font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.brand.opacity(0.35)))
            .buttonStyle(.plain)
    }
}

struct IntervalBox: View {
    @Environment(\.horizontalSizeClass) private var widthClass
    let label: String
    let value: String
    let tint: Color
    var editable = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 3) {
                    Text(label).font(.caption.bold()).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.65)
                    Spacer(minLength: 0)
                    if editable { Image(systemName: "pencil").font(.caption2).foregroundStyle(tint) }
                }
                Text(value).font(.system(size: widthClass == .regular ? 32 : 26, weight: .black, design: .rounded))
                    .monospacedDigit().foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.5)
            }.padding(10).frame(maxWidth: .infinity, minHeight: widthClass == .regular ? 88 : 72, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(tint.opacity(0.45), lineWidth: 1.4))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!editable).accessibilityLabel("\(label), \(value)")
    }
}

struct NumericTimerEditor: View {
    @Environment(\.dismiss) private var dismiss
    private enum Entry: Hashable { case minutes, seconds, rounds }
    @FocusState private var focus: Entry?
    @State private var minutes: String
    @State private var seconds: String
    @State private var rounds: String
    let field: TimerField
    let workout: Workout
    let apply: (Int) -> Void
    init(field: TimerField, workout: Workout, apply: @escaping (Int) -> Void) {
        self.field = field; self.workout = workout; self.apply = apply
        let value = field.value(in: workout)
        _minutes = State(initialValue: String(value / 60))
        _seconds = State(initialValue: String(format: "%02d", value % 60))
        _rounds = State(initialValue: String(value))
    }
    private var raw: Int {
        field == .rounds ? (Int(rounds) ?? 0) : (Int(minutes) ?? 0) * 60 + (Int(seconds) ?? 0)
    }
    private var range: ClosedRange<Int> { field.limits(in: workout) }
    private var value: Int { min(range.upperBound, max(range.lowerBound, raw)) }
    private func set(_ newValue: Int) {
        let n = min(range.upperBound, max(range.lowerBound, newValue))
        if field == .rounds { rounds = String(n) }
        else { minutes = String(n / 60); seconds = String(format: "%02d", n % 60) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if field == .rounds {
                        numeric("Rounds", text: $rounds, entry: .rounds, limit: 2)
                        HStack { preset("−1") { set(value - 1) }; preset("+1") { set(value + 1) } }
                    } else {
                        HStack(alignment: .bottom, spacing: 10) {
                            numeric("Minutes", text: $minutes, entry: .minutes, limit: 4)
                            Text(":").font(.largeTitle.bold()).padding(.bottom, 13)
                            numeric("Seconds", text: $seconds, entry: .seconds, limit: 3)
                        }
                        Text(clockText(Double(value))).font(.headline).foregroundStyle(.secondary).monospacedDigit()
                        TimeAdjustmentRows { delta in set(value + delta); focus = nil }
                    }
                    Action(title: field == .rounds ? "Set rounds" : "Set time", icon: "checkmark") {
                        apply(value); dismiss()
                    }
                    .disabled(raw < range.lowerBound || raw > range.upperBound)
                }.padding(20)
            }.background(Color.canvas)
                .navigationTitle(workout.kind == .run && field == .work ? "Run time" : workout.kind == .run && field == .rest ? "Walk time" : field.label)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer(); Button("Done") { focus = nil }
                    }
                }
                .onAppear { focus = field == .rounds ? .rounds : .seconds }
        }.presentationDetents([.large])
    }

    private func numeric(_ title: String, text: Binding<String>, entry: Entry, limit: Int) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.subheadline.bold()).foregroundStyle(.secondary)
            TextField("0", text: text)
                .keyboardType(.numberPad).focused($focus, equals: entry)
                .font(.system(size: 40, weight: .black, design: .rounded)).monospacedDigit()
                .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 75)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.brand.opacity(0.4)))
                .onChange(of: text.wrappedValue) { _, new in
                    let filtered = String(new.filter { "0123456789".contains($0) }.prefix(limit))
                    if filtered != new { text.wrappedValue = filtered }
                }
                .accessibilityLabel(title)
        }
    }
    private func preset(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: { action(); focus = nil }) {
            Text(title).font(.headline.bold()).foregroundStyle(Color.brand)
                .frame(maxWidth: .infinity, minHeight: 46)
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.brand.opacity(0.4), lineWidth: 1.3))
        }.buttonStyle(.plain)
    }
}



struct TimeAdjustmentRows: View {
    let onAdjust: (Int) -> Void
    private let steps = [15, 30, 45, 60]
    init(onAdjust: @escaping (Int) -> Void) { self.onAdjust = onAdjust }
    var body: some View {
        VStack(spacing: 8) {
            row(sign: 1)
            row(sign: -1)
        }
    }
    private func row(sign: Int) -> some View {
        HStack(spacing: 8) {
            ForEach(steps, id: \.self) { seconds in
                Button {
                    onAdjust(sign * seconds)
                } label: {
                    Text("\(sign > 0 ? "+" : "−")\(seconds)s")
                        .font(.headline.bold()).lineLimit(1).minimumScaleFactor(0.65)
                        .foregroundStyle(Color.brand)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.brand.opacity(0.4), lineWidth: 1.3))
                }.buttonStyle(.plain)
                .accessibilityLabel("\(sign > 0 ? "Add" : "Subtract") \(seconds) seconds")
            }
        }
    }
}
