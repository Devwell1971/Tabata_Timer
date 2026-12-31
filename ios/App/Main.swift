import SwiftUI
import Combine
import StoreKit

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
                .onChange(of: phase, initial: true) { _, value in
                    DispatchQueue.main.async { store.foreground(value == .active) }
                }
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
        .fullScreenCover(isPresented: $store.showingTimer) { TimerScreen().environmentObject(store).tint(.brand) }
        .sheet(isPresented: Binding(get: { store.showingUpgrade && !store.showingTimer }, set: { if !$0 { store.showingUpgrade = false } })) {
            LifetimeUpgradeView().environmentObject(store).tint(.brand)
        }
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
                VStack(alignment: .leading, spacing: 0) {
                    (Text("Workout Timer ") + Text("Pro").foregroundColor(.brand))
                        .font(.system(size: 29, weight: .black)).lineLimit(1).minimumScaleFactor(0.65)
                    (Text("by ") + Text("Flexibeast").foregroundColor(.brand)).font(.title3.bold())
                }.italic().accessibilityElement(children: .ignore).accessibilityLabel("Workout Timer Pro by Flexibeast")
                TrialStatusCard()
                QuickTimesSection()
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


struct TrialStatusCard: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        Button { store.openUpgrade() } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Label(store.isPro ? "Lifetime Pro" : store.trialRemaining == 0 ? "Trial complete" : "\(store.trialRemaining) of 10 free workouts left",
                          systemImage: store.isPro ? "checkmark.seal.fill" : "flag.checkered")
                        .font(.subheadline.bold()).foregroundStyle(Color.brand)
                    Spacer(minLength: 4)
                    if !store.isPro {
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.brand)
                    }
                }
                if !store.isPro {
                    ProgressView(value: Double(TrialLedger.limit - store.trialRemaining), total: Double(TrialLedger.limit))
                        .tint(.brand)
                        .accessibilityHidden(true)
                    Text(store.trialRemaining == 0 ? "Unlock unlimited workouts to start again." : "All features included. Then pay once for unlimited workouts.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Unlimited workouts · no subscription").font(.caption).foregroundStyle(.secondary)
                }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.brand.opacity(0.075), in: RoundedRectangle(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).stroke(Color.brand.opacity(0.18)) }
        }.buttonStyle(.plain)
        .accessibilityHint(store.isPro ? "Manage lifetime access" : "View the one-time upgrade")
    }
}

struct LifetimeUpgradeView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .center, spacing: 10) {
                        Image(systemName: store.isPro ? "checkmark.seal.fill" : "timer")
                            .font(.system(size: 52, weight: .semibold)).foregroundStyle(Color.brand)
                            .padding(.top, 8)
                        Text(store.isPro ? "Your lifetime access is active." : "Pay once. Train forever.")
                            .font(.largeTitle.bold()).multilineTextAlignment(.center)
                        Text(store.isPro ? "Unlimited workouts. No subscription." : store.trialRemaining == 0
                             ? "You’ve completed all 10 free workouts."
                             : "\(store.trialRemaining) of 10 free workouts remaining.")
                            .font(.headline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        if !store.isPro {
                            Text("Enjoy every feature during your first 10 completed workouts. Unlock unlimited workouts whenever you’re ready.")
                                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                    }.frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 14) {
                        benefit("Unlimited workouts", "timer")
                        benefit("All timer types and custom sessions", "slider.horizontal.3")
                        benefit("Unlimited saved quick times", "bookmark.fill")
                        benefit("Voice coaching and audio cues", "speaker.wave.2.fill")
                        benefit("Training history and statistics", "chart.bar.fill")
                    }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))

                    if !store.isPro {
                        VStack(spacing: 10) {
                            if let product = store.lifetimeProduct {
                                Text(product.displayPrice).font(.system(size: 41, weight: .black)).foregroundStyle(Color.brand)
                                Text("One-time payment • No subscription").font(.subheadline).foregroundStyle(.secondary)
                                Action(title: store.upgradeTitle, icon: "lock.open.fill") {
                                    Task { await store.purchaseLifetime() }
                                }.disabled(store.purchaseBusy || !store.entitlementChecked)
                            } else if store.loadingProduct {
                                ProgressView("Loading App Store price…").padding(8)
                            } else {
                                Text("App Store price is currently unavailable.").font(.subheadline).foregroundStyle(.secondary)
                                Action(title: "Check price again", icon: "arrow.clockwise", filled: false) {
                                    Task { await store.loadLifetimeProduct() }
                                }.disabled(store.purchaseBusy)
                            }
                        }.frame(maxWidth: .infinity)
                    }

                    if store.purchaseBusy {
                        ProgressView("Checking with the App Store…").frame(maxWidth: .infinity)
                    }
                    if let notice = store.purchaseNotice {
                        Text(notice).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                    }
                    Button("Restore purchases") { Task { await store.restoreLifetime() } }
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(store.purchaseBusy)
                    Button(store.isPro || store.trialRemaining == 0 ? "Done" : "Continue free") { store.showingUpgrade = false }
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(store.purchaseBusy)
                    if !store.isPro {
                        Text("No automatic charge. Your saved workouts and history remain available even after the free allowance ends.")
                            .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    }
                }.padding(22)
            }.background(Color.canvas).navigationTitle("Lifetime Pro").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close") { store.showingUpgrade = false }.disabled(store.purchaseBusy)
                    }
                }
        }.interactiveDismissDisabled(store.purchaseBusy)
    }

    private func benefit(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.headline).foregroundStyle(.primary)
            .labelStyle(.titleAndIcon)
    }
}
