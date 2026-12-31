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
                    NavigationLink { Builder(workout: .preset(kind)) } label: { WorkoutRow(workout: .preset(kind)) }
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
                    LabeledContent("Rest each minute", value: "\(workout.rest)s")
                } else {
                    SecondsRow(title: workout.kind == .run ? "Run" : "Work", value: $workout.work, minimum: 1)
                    SecondsRow(title: workout.kind == .run ? "Walk" : "Rest", value: $workout.rest)
                    if workout.rest > 0 { Toggle("Rest after final round of each set", isOn: $workout.finalRest) }
                }
                Stepper("Rounds · \(workout.rounds)", value: $workout.rounds, in: 1...99)
                Stepper("Sets · \(workout.sets)", value: $workout.sets, in: 1...20)
                if workout.sets > 1 { SecondsRow(title: "Set break", value: $workout.recovery) }
                SecondsRow(title: "Cool down", value: $workout.cooldown)
            }
            Section("Exercises in rotation, separated by commas") {
                TextField("Squats, lunges, press-ups", text: $workout.exercises, axis: .vertical)
            }
            Section {
                Action(title: editingTimer ? "Apply changes" : "Start workout", icon: editingTimer ? "checkmark" : "play.fill") {
                    if editingTimer { store.change(workout); dismiss() }
                    else { store.open(workout, start: true) }
                }.disabled(!valid)
                Button("Save to My quick times") {
                    var copy = workout; copy.id = UUID(); copy.favourite = false
                    store.saveQuickTime(copy)
                    if editingTimer { store.change(workout) }
                    dismiss()
                }.disabled(!valid)
                Button("Save workout") {
                    store.saveWorkout(workout)
                    if editingTimer { store.change(workout) }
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

private struct SecondsRow: View {
    var title: String
    @Binding var value: Int
    var minimum = 0
    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField("Seconds", value: Binding(get: { value }, set: { value = min(3600, max(minimum, $0)) }), format: .number)
                .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 65)
            Text("s").foregroundStyle(.secondary)
            Stepper(title, value: $value, in: minimum...3600).labelsHidden()
        }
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
    @State private var editor: QuickTimeRequest?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("My quick times").font(.title2.bold())
                Spacer()
                Button { editor = .new() } label: { Label("Add time", systemImage: "plus").font(.subheadline.bold()) }
            }
            if store.data.quickTimes.isEmpty {
                Button { editor = .new() } label: {
                    Label("Save your first time", systemImage: "plus").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.brand.opacity(0.45), lineWidth: 1.4))
                }.buttonStyle(.plain)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8), count: 3), spacing: 8) {
                    ForEach(store.data.quickTimes.prefix(3)) { workout in
                        QuickTimeTile(workout: workout, edit: {
                            editor = QuickTimeRequest(workout: workout, existing: true)
                        }, open: { store.open(workout) })
                    }
                }
            }
            HStack {
                Spacer()
                NavigationLink { QuickTimesList() } label: {
                    Label("All saved times (\(store.data.quickTimes.count))", systemImage: "chevron.right")
                        .font(.subheadline.bold())
                }
            }
        }
        .sheet(item: $editor) { request in
            NavigationStack { QuickTimeEditor(request: request) }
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
                        .padding(.trailing, 18)
                    Text(clockText(Double(workout.total))).font(.system(size: 26, weight: .black, design: .rounded))
                        .foregroundStyle(workout.kind.tint).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4)
                    Text(workout.name).font(.caption.bold()).lineLimit(2).foregroundStyle(.primary)
                    Text(workout.quickDetail).font(.caption2).lineLimit(2).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
                    .padding(10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(workout.kind.tint.opacity(0.38), lineWidth: 1.3))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Load \(workout.name), \(workout.kind.rawValue)")
            Button(action: edit) {
                Image(systemName: "pencil").font(.caption.bold()).foregroundStyle(Color.brand)
                    .frame(width: 38, height: 38).contentShape(Rectangle())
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
                TextField("Name (optional)", text: $workout.name)
            }
            if workout.kind == .basic {
                Section("Countdown") {
                    Button { field = .countdown } label: {
                        LabeledContent("Set time", value: clockText(Double(workout.work)))
                            .font(.title2.bold()).foregroundStyle(Color.brand)
                    }.buttonStyle(.plain)
                    HStack {
                        ForEach([15, 30, 45, 60], id: \.self) { seconds in
                            Button("\(seconds)s") { workout.setField(.countdown, value: seconds) }
                                .buttonStyle(.borderless).font(.headline).frame(maxWidth: .infinity, minHeight: 42)
                        }
                    }
                    HStack {
                        Button("−15s") { workout.setField(.countdown, value: workout.work - 15) }.buttonStyle(.borderless).frame(maxWidth: .infinity, minHeight: 44)
                        Button("+15s") { workout.setField(.countdown, value: workout.work + 15) }.buttonStyle(.borderless).frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            } else if workout.kind == .stopwatch {
                Section { Text("Counts up from zero. No duration is required.").foregroundStyle(.secondary) }
            } else {
                Section("Intervals") {
                    HStack(spacing: 8) {
                        IntervalBox(label: "Work", value: clockText(Double(workout.work)), tint: .coral) { field = .work }
                        IntervalBox(label: "Rest", value: clockText(Double(workout.rest)), tint: .teal) { field = .rest }
                        IntervalBox(label: "Rounds", value: String(workout.rounds), tint: .brand) { field = .rounds }
                    }.listRowInsets(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10))
                    Stepper("Sets · \(workout.sets)", value: $workout.sets, in: 1...20)
                    LabeledContent("Total duration", value: clockText(Double(workout.total))).font(.headline)
                }
                Section("Advanced settings") {
                    SecondsRow(title: "Warm up", value: $workout.warmup)
                    SecondsRow(title: "Cool down", value: $workout.cooldown)
                    if workout.sets > 1 { SecondsRow(title: "Set break", value: $workout.recovery) }
                    Toggle("Rest after final round", isOn: $workout.finalRest)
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
                }.frame(height: 160)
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
        Binding(get: { store.options[keyPath: path] }, set: { store.data.options[keyPath: path] = $0; store.persist() })
    }
    var body: some View {
        Form {
            Section("Your access") {
                Label(store.isPro ? "Lifetime Pro active" : "\(store.trialRemaining) of 10 free workouts left",
                      systemImage: store.isPro ? "checkmark.seal.fill" : "flag.checkered")
                    .foregroundStyle(Color.brand)
                if !store.isPro {
                    Text("All features are available during your 10 free completed workouts. Then unlock unlimited access with a single payment.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button(store.isPro ? "Manage lifetime access" : "Unlock lifetime access") { store.openUpgrade() }
                Button("Restore purchases") { store.openUpgrade(restore: true) }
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
                Slider(value: Binding(get: { Double(store.options.soundLevel) }, set: { store.data.options.cueVolume = $0; store.persist() }), in: 0...1)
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
                Toggle("Lock Screen alerts", isOn: Binding(get: { store.options.alerts }, set: { on in
                    if !on { store.data.options.alerts = false; store.sync(); return }
                    Task {
                        let allowed = await store.cues.requestAlerts()
                        store.data.options.alerts = allowed
                        if !allowed { store.message = "Allow notifications in iPhone Settings to receive Lock Screen alerts." }
                        store.sync()
                    }
                }))
            } footer: {
                Text("Live Activity shows total workout time. With alerts enabled, iOS can signal changes when the app is in the background. Focus, silent mode and notification settings can suppress sound. For long workouts we schedule the next 59 changes and the finish. Reopen to refresh. Keep the app open for voice and countdown cues.")
            }
            Section("Discover FlexiBeast") {
                Link(destination: URL(string: "https://www.flexibeast.co.uk")!) {
                    Label("Visit FlexiBeast", systemImage: "arrow.up.right.square")
                }
            }
            Section("Workout Timer Pro by Flexibeast") {
                NavigationLink("What’s new") {
                    List {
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
                        Text("Workout Timer Pro by Flexibeast stores your settings, workouts and training history on this device. This version has no app account, tracking, advertising or analytics. Apple handles optional lifetime purchases through your Apple Account. A small on-device trial record, separate from your deletable history, may remain in Keychain after reinstalling. Your device backup settings may include local training data. Swipe left in Workouts or Stats to remove individual entries. Deleting the app removes its local training data.\n\nOptional notifications and Live Activities can show your workout name and timing on the Lock Screen. Turn these off in Settings if you prefer. You can also manage notification permissions in iPhone Settings.")
                            .padding()
                    }.navigationTitle("Privacy")
                }
                Text("Version 1.02 · Build 4").foregroundStyle(.secondary)
            }
        }.navigationTitle("Settings")
    }
}

