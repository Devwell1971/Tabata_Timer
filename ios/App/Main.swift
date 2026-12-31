import SwiftUI
import Combine

extension Color {
    static let violet = Color(red: 0.42, green: 0.12, blue: 0.95)
    static let coral = Color(red: 1, green: 0.25, blue: 0.22)
    static let canvas = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.045, green: 0.04, blue: 0.1, alpha: 1) : UIColor(red: 0.974, green: 0.97, blue: 1, alpha: 1)
    })
    static let brand = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.69, green: 0.54, blue: 1, alpha: 1) : UIColor(red: 0.37, green: 0.07, blue: 0.85, alpha: 1)
    })
}
extension Kind {
    var tint: Color {
        switch self {
        case .tabata: return .coral
        case .hiit: return .orange
        case .emom: return .blue
        case .run: return .teal
        default: return .brand
        }
    }
}

struct Action: View {
    let title: String, icon: String
    var colour: Color = .violet
    var filled = true
    let perform: () -> Void
    var body: some View {
        Button(action: perform) {
            Label(title, systemImage: icon).font(.headline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(filled ? Color.white : Color.primary)
                .background { if filled { RoundedRectangle(cornerRadius: 16).fill(colour.gradient) } }
                .overlay { if !filled { RoundedRectangle(cornerRadius: 16).stroke(colour, lineWidth: 1.6) } }
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

@main
struct WorkoutTimerProApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Root().environmentObject(store)
                .preferredColorScheme(store.options.theme == "Light" ? .light : store.options.theme == "Dark" ? .dark : nil)
                .onChange(of: phase, initial: true) { _, value in store.foreground(value == .active) }
        }
    }
}

struct Root: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        TabView {
            NavigationStack { Home() }.tabItem { Label("Home", systemImage: "house.fill") }
            NavigationStack { LibraryView() }.tabItem { Label("Workouts", systemImage: "dumbbell.fill") }
            NavigationStack { Stats() }.tabItem { Label("Stats", systemImage: "chart.bar.fill") }
            NavigationStack { SettingsView() }.tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(.brand)
        .onChange(of: store.options.theme) { _,_ in store.persist() }
        .fullScreenCover(isPresented: $store.showingTimer) { TimerScreen().environmentObject(store).tint(.brand) }
        .alert("Workout Timer Pro", isPresented: Binding(get: { store.message != nil && !store.showingTimer }, set: { if !$0 { store.message = nil } })) {
            Button("OK") { store.message = nil }
        } message: { Text(store.message ?? "") }
    }
}

struct Home: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [.purple,.cyan], startPoint: .leading, endPoint: .trailing))
                        Circle().fill(Color.indigo).padding(5)
                        Image(systemName: "play.fill").foregroundStyle(.white)
                    }.frame(width: 50,height: 50)
                    VStack(alignment: .leading, spacing: 0) {
                        (Text("Workout Timer ") + Text("Pro").foregroundColor(.brand))
                            .font(.system(size: 29, weight: .black)).lineLimit(1).minimumScaleFactor(0.65)
                        (Text("by ") + Text("Flexibeast").foregroundColor(.brand)).font(.title3.bold())
                    }.italic()
                }.accessibilityElement(children: .ignore).accessibilityLabel("Workout Timer Pro by Flexibeast")
                Color.clear.aspectRatio(2.1, contentMode: .fit)
                    .background { Image("Hero").resizable().scaledToFill() }
                    .overlay(alignment: .leading) {
                        Text("Ready\nto train?").font(.system(size: 39, weight: .black)).italic()
                            .foregroundStyle(.white).padding(.leading, 20).minimumScaleFactor(0.6)
                    }.clipShape(RoundedRectangle(cornerRadius: 22))
                Text("Quick start").font(.title.bold())
                LazyVGrid(columns: [GridItem(.flexible()),GridItem(.flexible())], spacing: 12) {
                    ForEach([Kind.basic, .tabata, .hiit, .emom]) { kind in
                        Button {
                            store.open(.preset(kind))
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: kind.symbol).font(.system(size: 35, weight: .semibold)).foregroundStyle(kind.tint)
                                Text(kind.rawValue).font(.title3.bold()).foregroundStyle(.primary)
                            }.frame(maxWidth: .infinity, minHeight: 104)
                                .background(kind.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 19))
                        }.buttonStyle(.plain)
                    }
                }
                NavigationLink {
                    Builder(workout: .preset(.custom))
                } label: {
                    HStack {
                        Image(systemName: Kind.custom.symbol).foregroundStyle(Color.brand)
                        Text("Custom intervals").font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right")
                    }.padding(18).background(Color.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)
                if !store.data.library.filter(\.favourite).isEmpty {
                    Text("Favourites").font(.title2.bold())
                    ForEach(store.data.library.filter(\.favourite)) { w in
                        Button { store.open(w) } label: { WorkoutRow(workout: w) }.buttonStyle(.plain)
                    }
                }
            }.padding(18)
        }.background(Color.canvas).toolbar(.hidden, for: .navigationBar)
        .onAppear {
            #if DEBUG
            print("[WorkoutTimer] Home appeared")
            #endif
        }
    }
}

struct WorkoutRow: View {
    let workout: Workout
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: workout.kind.symbol).font(.title2).foregroundStyle(workout.kind.tint).frame(width: 32)
            VStack(alignment: .leading, spacing: 5) {
                Text(workout.name).font(.headline)
                Text("\(workout.sets * workout.rounds) rounds · " + clockText(Double(workout.total))).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if workout.favourite { Image(systemName: "star.fill").foregroundStyle(.orange) }
        }.padding(.vertical, 5).contentShape(Rectangle())
    }
}
