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
                Toggle("Three-second countdown", isOn: option(\.countdown))
                Toggle("Haptics", isOn: option(\.haptics))
                Button("Test sound") {
                    store.cues.activate()
                    store.cues.play(store.options.tone)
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
            Section("Workout Timer Pro by Flexibeast") {
                NavigationLink("What’s new") {
                    List {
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
                        Text("Workout Timer Pro by Flexibeast stores your settings, workouts and training history on this device. This version has no account, tracking, advertising or analytics. Your device backup settings may include this data. Swipe left in Workouts or Stats to remove individual entries. Deleting the app removes its local data.\n\nOptional notifications and Live Activities can show your workout name and timing on the Lock Screen. Turn these off in Settings if you prefer. You can also manage notification permissions in iPhone Settings.")
                            .padding()
                    }.navigationTitle("Privacy")
                }
                Text("Version 1.0 · Build 1").foregroundStyle(.secondary)
            }
        }.navigationTitle("Settings")
    }
}
