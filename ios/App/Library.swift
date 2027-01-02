import SwiftUI
import Charts

struct LibraryView: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        List {
            Section("Saved workouts") {
                if store.data.library.isEmpty { Text("Save a workout to reuse your own timings.").foregroundStyle(.secondary) }
                ForEach(store.data.library) { workout in
                    NavigationLink { Builder(workout: workout) } label: { WorkoutRow(workout: workout) }
                        .swipeActions(edge: .leading) {
                            Button {
                                var w = workout; w.favourite.toggle(); store.saveWorkout(w)
                            } label: { Label("Favourite", systemImage: "star") }.tint(.orange)
                        }
                }.onDelete { indices in store.data.library.remove(atOffsets: indices); store.persist() }
            }
            Section("Training plans") {
                ForEach([Kind.tabata, .hiit, .emom, .circuit, .run, .amrap]) { kind in
                    NavigationLink { Builder(workout: store.standardWorkout(kind), standardTimer: true) } label: { WorkoutRow(workout: store.standardWorkout(kind)) }
                }
            }
        }.navigationTitle("Workouts")
            .toolbar {
                NavigationLink { Builder(workout: .preset(.custom)) } label: { Label("New workout", systemImage: "plus") }
            }
    }
}

struct Builder: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var workout: Workout
    var editingTimer = false
    var standardTimer = false
    private var valid: Bool { !workout.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        Form {
            Section {
                TextField("Workout name", text: $workout.name)
                Toggle("Favourite", isOn: $workout.favourite)
                LabeledContent("Duration", value: clockText(Double(workout.total))).font(.headline)
            }
            Section("Intervals") {
                SecondsRow(title: "Warm up", value: $workout.warmup)
                if workout.kind == .emom {
                    Stepper("Work · \(workout.work)s", value: $workout.work, in: 1...60)
                        .onChange(of: workout.work) { _, n in workout.rest = 60 - n }
                        .intervalOption()
                    LabeledContent("Rest each minute", value: "\(workout.rest)s").intervalOption()
                } else {
                    SecondsRow(title: workout.kind == .run ? "Run" : "Work", value: $workout.work, minimum: 1)
                    SecondsRow(title: workout.kind == .run ? "Walk" : "Rest", value: $workout.rest)
                    if workout.rest > 0 { Toggle("Rest after final round of each set", isOn: $workout.finalRest).intervalOption() }
                }
                Stepper("Rounds · \(workout.rounds)", value: $workout.rounds, in: 1...99).intervalOption()
                Stepper("Sets · \(workout.sets)", value: $workout.sets, in: 1...20).intervalOption()
                if workout.sets > 1 { SecondsRow(title: "Rest", subtitle: "Between sets", value: $workout.recovery) }
                SecondsRow(title: "Cool down", value: $workout.cooldown)
            }
            Section("Exercises in rotation, separated by commas") {
                TextField("Squats, lunges, press-ups", text: $workout.exercises, axis: .vertical)
            }
            Section {
                Action(title: editingTimer ? "Apply changes" : "Start workout", icon: editingTimer ? "checkmark" : "play.fill") {
                    if editingTimer { store.change(workout); dismiss() }
                    else { store.open(workout, start: true, standard: standardTimer) }
                }.disabled(!valid)
                Button("Save to My quick times") {
                    var copy = workout; copy.id = UUID(); copy.favourite = false
                    store.saveQuickTime(copy)
                    if editingTimer { store.change(workout) }
                    else if standardTimer { store.rememberStandardWorkout(workout) }
                    dismiss()
                }.disabled(!valid)
                Button("Save workout") {
                    store.saveWorkout(workout)
                    if editingTimer { store.change(workout) }
                    else if standardTimer { store.rememberStandardWorkout(workout) }
                    dismiss()
                }.disabled(!valid)
                if store.data.library.contains(where: { $0.id == workout.id }) {
                    Button("Save as a copy") {
                        var copy = workout; copy.id = UUID(); copy.name += " copy"
                        store.saveWorkout(copy); dismiss()
                    }.disabled(!valid)
                }
            }
        }.navigationTitle("Workout details").navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar { if editingTimer { Button("Cancel") { dismiss() } } }
    }
}

// The same visible editable-field treatment is used in every workout and quick-time editor.
private extension View {
    func intervalOption() -> some View {
        self
            .foregroundStyle(Color.brand)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 40)
            .background(Color.brand.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .leading) {
                Capsule().fill(Color.brand.opacity(0.70)).frame(width: 3)
                    .padding(.vertical, 5).allowsHitTesting(false)
            }
            .listRowInsets(EdgeInsets(top: 3, leading: 10, bottom: 3, trailing: 10))
            .listRowSeparator(.hidden)
    }
}

private struct SecondsRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var subtitle: String? = nil
    @Binding var value: Int
    var minimum = 0
    var body: some View {
        let layout = typeSize > .xLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.brand)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            HStack(spacing: 5) {
                Spacer(minLength: 4)
                TextField("Seconds", value: Binding(get: { value }, set: { value = min(3600, max(minimum, $0)) }), format: .number)
                    .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: typeSize > .xLarge ? 90 : 52)
                    .foregroundStyle(Color.primary)
                    .accessibilityLabel(subtitle.map { "\(title), \($0), seconds" } ?? "\(title), seconds")
                Text("s").foregroundStyle(.secondary)
                Stepper(subtitle.map { "\(title), \($0)" } ?? title, value: $value, in: minimum...3600).labelsHidden()
            }
        }.intervalOption()
    }
}

// Reusable quick times are full Workout snapshots, independent from the workout library.
struct QuickTimeRequest: Identifiable {
    let id = UUID()
    var workout: Workout
    var existing = false
    static func new(from workout: Workout = .preset(.basic)) -> QuickTimeRequest {
        var copy = workout; copy.id = UUID(); copy.favourite = false
        return QuickTimeRequest(workout: copy)
    }
}

struct QuickTimesSection: View {
    @EnvironmentObject private var store: Store
    @Binding var editor: QuickTimeRequest?
    let width: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize || width < 260
        let count = large ? 1 : (width < 308 || typeSize > .xLarge ? 2 : 3)
        let row = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 4) {
            row {
                Text("My quick times").font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("home.quickTimesHeading")
                    .layoutPriority(1)
                if !large { Spacer(minLength: 0) }
                HomeAccessBadge()
            }
            if store.data.quickTimes.isEmpty {
                Button { editor = .new() } label: {
                    Label("Save your first time", systemImage: "plus").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.brand.opacity(0.45), lineWidth: 1.4))
                }.buttonStyle(.plain)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8), count: count), spacing: 8) {
                    ForEach(store.data.quickTimes.prefix(3)) { workout in
                        QuickTimeTile(workout: workout, edit: {
                            editor = QuickTimeRequest(workout: workout, existing: true)
                        }, open: { store.open(workout) })
                    }
                }
            }
            row {
                Button { editor = .new() } label: {
                    Label("Time", systemImage: "plus")
                        .font(.subheadline.bold())
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.brand)
                .accessibilityLabel("Add time")
                .accessibilityIdentifier("home.addTime")
                if !large { Spacer(minLength: 0) }
                NavigationLink { QuickTimesList() } label: {
                    Label("All saved times (\(store.data.quickTimes.count))", systemImage: "chevron.right")
                        .font(.subheadline.bold())
                        .frame(minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("home.allSavedTimes")
            }
        }
    }
}

struct QuickTimeTile: View {
    let workout: Workout
    var edit: () -> Void
    var open: () -> Void
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(workout.kind == .basic ? "Basic" : workout.kind.rawValue)
                        .font(.caption.bold()).foregroundStyle(workout.kind.tint).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.trailing, 26)
                    Text(clockText(Double(workout.total))).font(.system(size: 26, weight: .black, design: .rounded))
                        .foregroundStyle(workout.kind.tint).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4)
                    Text(workout.name).font(.caption.bold()).lineLimit(2).foregroundStyle(.primary)
                    Text(workout.quickDetail).font(.caption2).lineLimit(2).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                    .padding(10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(workout.kind.tint.opacity(0.38), lineWidth: 1.3))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Load \(workout.name), \(workout.kind.rawValue)")
            Button(action: edit) {
                Image(systemName: "pencil").font(.caption.bold()).foregroundStyle(Color.brand)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Edit \(workout.name)")
        }
    }
}

struct QuickTimesList: View {
    @EnvironmentObject private var store: Store
    @State private var editor: QuickTimeRequest?
    var body: some View {
        List {
            if store.data.quickTimes.isEmpty { Text("No saved times. Add one to get started.").foregroundStyle(.secondary) }
            ForEach(store.data.quickTimes) { workout in
                HStack {
                    Button { store.open(workout) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(workout.name).font(.headline)
                            Text(workout.kind.rawValue + " · " + clockText(Double(workout.total)) + " · " + workout.quickDetail)
                                .font(.caption).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button { editor = QuickTimeRequest(workout: workout, existing: true) } label: {
                        Image(systemName: "pencil").font(.headline).frame(width: 44, height: 44)
                    }.buttonStyle(.borderless).accessibilityLabel("Edit \(workout.name)")
                }
            }.onDelete { indices in store.data.quickTimes.remove(atOffsets: indices); store.persist() }
        }.navigationTitle("All saved times")
            .toolbar { Button { editor = .new() } label: { Label("Add time", systemImage: "plus") } }
            .sheet(item: $editor) { request in NavigationStack { QuickTimeEditor(request: request) } }
    }
}

struct QuickTimeEditor: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var workout: Workout
    @State private var typeDrafts: [Kind: Workout] = [:]
    @State private var field: TimerField?
    @State private var confirmDelete = false
    private let existing: Bool
    init(request: QuickTimeRequest) {
        _workout = State(initialValue: request.workout)
        existing = request.existing
    }
    private var type: Binding<Kind> {
        Binding(get: { workout.kind }, set: { kind in
            guard kind != workout.kind else { return }
            typeDrafts[workout.kind] = workout
            let old = workout
            var next = typeDrafts[kind] ?? .preset(kind)
            next.id = old.id
            if !old.name.isEmpty && old.name != old.kind.rawValue && old.name != "My intervals" { next.name = old.name }
            workout = next
        })
    }
    var body: some View {
        Form {
            Section("Quick time") {
                Picker("Timer type", selection: type) {
                    ForEach(Kind.allCases) { kind in Text(kind.rawValue).tag(kind) }
                }
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Text("Timer name").font(.subheadline.bold())
                        Text("Optional").font(.caption).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 9) {
                        Image(systemName: "pencil").foregroundStyle(Color.brand)
                        TextField("Enter a name", text: $workout.name)
                            .accessibilityLabel("Timer name, optional")
                    }
                    .padding(10)
                    .background(Color.brand.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.brand.opacity(0.6), lineWidth: 1.3))
                }.padding(.vertical, 4)
            }
            if workout.kind == .basic {
                Section("Countdown") {
                    Button { field = .countdown } label: {
                        LabeledContent("Set time", value: clockText(Double(workout.work)))
                            .font(.title2.bold()).foregroundStyle(Color.brand)
                    }.buttonStyle(.plain)
                    TimeAdjustmentRows { delta in
                        workout.setField(.countdown, value: workout.work + delta)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10))
                }
            } else if workout.kind == .stopwatch {
                Section { Text("Counts up from zero. No duration is required.").foregroundStyle(.secondary) }
            } else {
                Section("Intervals") {
                    let fields = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                    fields {
                        IntervalBox(label: workout.kind == .run ? "Run" : "Work", value: clockText(Double(workout.work)), tint: .coral) { field = .work }
                        IntervalBox(label: workout.kind == .run ? "Walk" : "Rest", value: clockText(Double(workout.rest)), tint: .teal) { field = .rest }
                        IntervalBox(label: "Rounds", value: String(workout.rounds), tint: .brand) { field = .rounds }
                    }.listRowInsets(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10))
                    Stepper("Sets · \(workout.sets)", value: $workout.sets, in: 1...20).intervalOption()
                    LabeledContent("Total duration", value: clockText(Double(workout.total))).font(.headline)
                }
                Section("Advanced settings") {
                    SecondsRow(title: "Warm up", value: $workout.warmup)
                    SecondsRow(title: "Cool down", value: $workout.cooldown)
                    if workout.sets > 1 { SecondsRow(title: "Rest", subtitle: "Between sets", value: $workout.recovery) }
                    Toggle("Rest after final round", isOn: $workout.finalRest).intervalOption()
                    TextField("Exercises, separated by commas", text: $workout.exercises, axis: .vertical)
                }
            }
            Section {
                Action(title: "Save time", icon: "checkmark") {
                    let name = workout.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    workout.name = name.isEmpty ? (workout.kind == .basic ? clockText(Double(workout.work)) : workout.kind.rawValue) : String(name.prefix(65))
                    store.saveQuickTime(workout); dismiss()
                }
                if existing { Button("Delete saved time", role: .destructive) { confirmDelete = true } }
            }
        }
        .navigationTitle(existing ? "Edit quick time" : "Add a quick time")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        .sheet(item: $field) { selected in
            NumericTimerEditor(field: selected, workout: workout) { value in workout.setField(selected, value: value) }
        }
        .confirmationDialog("Remove this saved time?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { store.deleteQuickTime(workout.id); dismiss() }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct Stats: View {
    @Environment(\.horizontalSizeClass) private var widthClass
    @EnvironmentObject private var store: Store
    private struct Day: Identifiable { var id: Date; var minutes: Double }
    private var days: [Day] {
        let calendar = Calendar.current
        return (0..<7).reversed().compactMap { i in
            guard let date = calendar.date(byAdding: .day, value: -i, to: calendar.startOfDay(for: Date())) else { return nil }
            let total = store.data.history.filter { calendar.isDate($0.date, inSameDayAs: date) }.reduce(0.0) { $0 + $1.duration }
            return Day(id: date, minutes: total / 60)
        }
    }
    var body: some View {
        List {
            Section("Last seven days") {
                Text("\(Int(days.reduce(0.0) { $0 + $1.minutes }.rounded())) minutes").font(.title.bold())
                Chart(days) { day in
                    BarMark(x: .value("Day", day.id, unit: .day), y: .value("Minutes", day.minutes))
                        .cornerRadius(5).foregroundStyle(Color.brand.gradient)
                }.chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) }
                }.frame(height: widthClass == .regular ? 270 : 160)
            }
            Section("History") {
                if store.data.history.isEmpty {
                    ContentUnavailableView("No sessions yet", systemImage: "chart.bar", description: Text("Your completed workouts will appear here."))
                }
                ForEach(store.data.history) { item in
                    DisclosureGroup {
                        ForEach(item.laps.indices, id: \.self) { i in
                            LabeledContent("Lap \(i+1)", value: String(format: "%.2f s", item.laps[i] - (i == 0 ? 0 : item.laps[i-1])))
                        }
                        Button("Repeat workout") { store.open(item.workout) }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.workout.name).font(.headline)
                            Text(item.date.formatted(date: .abbreviated, time: .shortened) + " · " + clockText(item.duration)).font(.subheadline)
                        }
                    }
                }.onDelete { indices in store.data.history.remove(atOffsets: indices); store.persist() }
            }
        }.navigationTitle("Stats")
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    private func option<T>(_ path: WritableKeyPath<Options, T>) -> Binding<T> {
        Binding(get: { store.options[keyPath: path] }, set: { store.data.options[keyPath: path] = $0; store.sync() })
    }
    var body: some View {
        Form {
            Section("Your access") {
                if !store.entitlementChecked {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Checking lifetime access…").foregroundStyle(.secondary)
                    }
                } else if store.isPro {
                    VStack(alignment: .leading, spacing: 5) {
                        Label("Lifetime access purchased", systemImage: "checkmark.seal.fill")
                            .font(.headline).foregroundStyle(Color.green)
                        Text("Unlimited workouts · No subscription")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Manage lifetime access") { store.openUpgrade() }.disabled(store.purchaseBusy)
                } else {
                    Label("\(store.trialRemaining) of 10 free workouts left", systemImage: "flag.checkered")
                        .foregroundStyle(Color.brand)
                    Text("All features included. Then pay once for lifetime unlimited workouts.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Unlock lifetime access") { store.openUpgrade() }.disabled(store.purchaseBusy)
                }
                Button("Restore purchases") { Task { await store.restoreLifetime() } }
                    .disabled(store.purchaseBusy)
                if store.restoringPurchases {
                    ProgressView("Checking purchases with Apple…")
                }
                if let notice = store.restoreNotice {
                    Text(notice).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Section("Appearance") {
                Picker("Theme", selection: option(\.theme)) {
                    ForEach(["System","Light","Dark"], id: \.self) { Text($0) }
                }
                Toggle("Keep screen awake", isOn: option(\.awake))
            }
            Section("Workout cues") {
                Toggle("Sound", isOn: option(\.sound))
                Picker("Alert", selection: option(\.tone)) {
                    ForEach(Tone.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Toggle("Voice coach", isOn: option(\.voice))
                LabeledContent("Cue volume", value: "\(Int(store.options.soundLevel * 100))%")
                Slider(value: Binding(get: { Double(store.options.soundLevel) }, set: { store.data.options.cueVolume = $0; store.sync() }), in: 0...1)
                Text("Voice is boosted and spoken only after the selected sound finishes.").font(.caption).foregroundStyle(.secondary)
                Button("Test voice coach") { store.cues.testVoice(options: store.options) }
                Toggle("Three-second countdown", isOn: option(\.countdown))
                Toggle("Haptics", isOn: option(\.haptics))
                Button("Test sound") {
                    store.cues.activate()
                    store.cues.play(store.options.tone, volume: store.options.soundLevel)
                }
            }
            Section {
                Toggle("Live Activity", isOn: option(\.live))
                Toggle("Background / Lock Screen alerts", isOn: Binding(
                    get: { store.options.alerts },
                    set: { store.setBackgroundAlerts($0) }
                ))
            } footer: {
                Text("Allow notifications to hear the selected alert when using another app or locking your device. Check Sounds in iOS notification settings; Focus and silent mode can suppress alerts. Voice and countdown beeps play while Workout Timer Pro is active. For long workouts we schedule the next 59 changes and the finish; reopen to refresh.")
            }
            Section("App Store") {
                Link(destination: URL(string: "https://apps.apple.com/app/id6854870540?action=write-review")!) {
                    Label("Rate This App", systemImage: "star")
                }
            }
            Section("Discover FlexiBeast") {
                Link(destination: URL(string: "https://www.flexibeast.co.uk")!) {
                    Label("Visit FlexiBeast", systemImage: "arrow.up.right.square")
                }
                Text("FlexiBeast is our parent app, bringing workout logging, nutrition, body measurements and progress tracking together in one place. Train independently or work with your personal trainer to stay on track.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Section {
                NavigationLink("What’s new") {
                    List {
                        Section("1.04 · More room for your workout") {
                            Text("Train with the independent Apple Watch app and its progress-ring timer, local workout settings, history and wrist alerts.")
                            Text("Voice coach says Get ready to work six seconds before work after a qualifying rest, and celebrates the final long rest.")
                            Text("Standard timers remember your last settings, even after closing the app. Named quick times stay independent.")
                            Text("Restore Lifetime Pro from Settings or the upgrade screen with clearer Apple verification and confirmation.")
                            Text("The Basic Timer displays Work rather than Running when started.")
                            Text("Workout timing and sound no longer depend on the timer screen. Enable background alerts to hear interval changes and completion when using another app or locking the device.")
                            Text("On iPad, use a larger timer alongside your controls. Resize the window to train beside another app.")
                            Text("Open iPhone Duo to see the clock and controls side by side. Partly fold it like a laptop to keep the clock above the controls.")
                            Text("On iPhone, turn the screen sideways for a clear clock and back for controls. Your workout continues through layout changes.")
                        }
                        Section("1.03 · Cleaner timers and simpler access") {
                            Text("The cleaner Home screen aligns compact GoPro and Pro access indicators with My quick times, with + Time and All saved times below the cards and direct Run/walk and Circuit shortcuts.")
                            Text("Only GoPro opens the upgrade screen; the green Pro indicator simply confirms your lifetime access.")
                            Text("Add or subtract 15, 30, 45 or 60 seconds; the named quick-time field is clearer.")
                            Text("Interval controls share a consistent design, with Rest between sets clearly labelled.")
                            Text("Rate the app from Settings or after a completed workout.")
                            Text("Settings confirms lifetime access and introduces the parent FlexiBeast app.")
                            Text("The installed icon is labelled WT. The full app name remains available for discovery.")
                        }
                        Section("1.02 · 10 free workouts and Lifetime Pro") {
                            Text("Try every feature for 10 completed workouts, then make one payment for unlimited workouts.")
                            Text("The trial counter is independent of workout history. Resets, discarded and unfinished timed sessions do not use a free workout.")
                            Text("Restore a lifetime purchase through Settings. No subscription or automatic charge.")
                        }
                        Section("1.01 · Quick times and voice coach") {
                            Text("Create and edit unlimited typed quick-time presets, including Tabata and HIIT.")
                            Text("Tap the timer to enter time with the number pad; choose 15, 30, 45 or 60 seconds and adjust by 15 seconds.")
                            Text("Landscape display shows just the time and workout state.")
                            Text("Larger Work, Rest and Rounds controls; Discover FlexiBeast in Settings.")
                            Text("Voice coach is on by default, with louder announcements after the alert sound finishes.")
                        }
                        Section("1.0 · First iPhone build") {
                            Text("Countdown, stopwatch and lap splits")
                            Text("Custom workouts, saved plans and training history")
                            Text("Voice prompts, Lock Screen alerts and Live Activities")
                            Text("Light, dark and system appearance")
                        }
                    }.navigationTitle("What’s new")
                }
                NavigationLink("Privacy") {
                    ScrollView {
                        Text("Workout Timer Pro by Flexibeast stores your settings, workouts and training history on this device. This version has no app account, tracking, advertising or analytics. Only the public timer landing-screen name and keywords are indexed locally for Spotlight Search; workout history and personal data are not indexed. Apple handles optional lifetime purchases through your Apple Account. A small on-device trial record, separate from your deletable history, may remain in Keychain after reinstalling. Your device backup settings may include local training data. Swipe left in Workouts or Stats to remove individual entries. Deleting the app removes its local training data.\n\nOptional notifications and Live Activities can show your workout name and timing on the Lock Screen. Turn these off in Settings if you prefer. You can also manage notification permissions in your device settings.")
                            .padding()
                    }.navigationTitle("Privacy")
                }
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.04") · Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "12")").foregroundStyle(.secondary)
            }
        }.navigationTitle("Settings")
    }
}

