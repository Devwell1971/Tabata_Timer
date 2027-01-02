import SwiftUI
import Combine
import StoreKit
import CoreSpotlight
import UniformTypeIdentifiers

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

struct WindowRegions {
    let folded: Bool
    let innerDisplay: Bool

    init(_ proxy: GeometryProxy) {
        #if compiler(>=6.4) && !WTP_SDK_27_0
        if #available(iOS 27.1, *) {
            // Only active divisions reserve space. A flat inner display
            // also reports an inactive division; a narrow split may not.
            folded = !proxy.reservedRegions(kind: .division).isEmpty
            innerDisplay = !proxy.reservedRegions(kind: .division, options: .includeInactive).isEmpty
            return
        }
        #endif
        folded = false
        innerDisplay = false
    }
}

struct Action: View {
    @Environment(\.horizontalSizeClass) private var widthClass
    let title: String, icon: String
    var colour: Color = .violet
    var filled = true
    let perform: () -> Void
    var body: some View {
        Button(action: perform) {
            Label(title, systemImage: icon).font(widthClass == .regular ? .title3.bold() : .headline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: widthClass == .regular ? 68 : 54)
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

// Index only the public timer landing screen, not any personal training data.
private enum TimerSearch {
    static let identifier = "net.flyingmile.workouttimerpro.home"
    static func indexHome() {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = "Workout Timer Pro by FlexiBeast"
        attributes.displayName = "Workout Timer Pro"
        attributes.contentDescription = "Start a countdown, stopwatch, Tabata, HIIT, EMOM, run/walk or circuit workout on iPhone or iPad."
        attributes.keywords = ["Workout timer", "Timer", "WT", "Tabata", "HIIT", "EMOM", "Circuit", "Run/walk", "Interval timer", "Stopwatch", "Gym rest timer", "Running intervals", "Countdown", "Custom intervals", "Fitness timer"]
        let item = CSSearchableItem(uniqueIdentifier: identifier,
                                    domainIdentifier: "net.flyingmile.workouttimerpro",
                                    attributeSet: attributes)
        item.expirationDate = .distantFuture
        CSSearchableIndex.default().indexSearchableItems([item]) { error in
            #if DEBUG
            if let error { print("[WorkoutTimer] Spotlight indexing: \(error.localizedDescription)") }
            #endif
        }
    }
}

struct Root: View {
    @EnvironmentObject private var store: Store
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    private var canRequestReview: Bool {
        store.reviewPending && scenePhase == .active && store.message == nil &&
        store.data.session == nil && !store.showingTimer && !store.showingUpgrade && !store.purchaseBusy
    }
    private enum Tab: Hashable { case home, workouts, stats, settings }
    @State private var selectedTab: Tab = .home
    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack { Home() }.tabItem { Label("Home", systemImage: "house.fill") }.tag(Tab.home)
            NavigationStack { LibraryView() }.tabItem { Label("Workouts", systemImage: "dumbbell.fill") }.tag(Tab.workouts)
            NavigationStack { Stats() }.tabItem { Label("Stats", systemImage: "chart.bar.fill") }.tag(Tab.stats)
            NavigationStack { SettingsView() }.tabItem { Label("Settings", systemImage: "gearshape") }.tag(Tab.settings)
        }
        .task { TimerSearch.indexHome() }
        .task(id: canRequestReview) { @MainActor in
            guard canRequestReview else { return }
            // Allow the completion alert and timer cover to dismiss. A new workout cancels this task.
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            guard !Task.isCancelled, canRequestReview else { return }
            store.consumeReview()
            requestReview()
        }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if activity.userInfo?[CSSearchableItemActivityIdentifier] as? String == TimerSearch.identifier {
                selectedTab = .home
            }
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
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editor: QuickTimeRequest?

    var body: some View {
        GeometryReader { proxy in
            #if compiler(>=6.4) && !WTP_SDK_27_0
            if #available(iOS 27.1, *), WindowRegions(proxy).folded {
                ArrangementView {
                    GeometryReader { pane in
                        panel(width: pane.size.width, showTimes: true, showWorkouts: false)
                    }
                } secondary: {
                    GeometryReader { pane in
                        panel(width: pane.size.width, showTimes: false, showWorkouts: true)
                    }
                }.arrangementViewStyle(.split)
            } else {
                panel(width: proxy.size.width, showTimes: true, showWorkouts: true)
            }
            #else
            panel(width: proxy.size.width, showTimes: true, showWorkouts: true)
            #endif
        }
        .background(Color.canvas)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $editor) { request in
            NavigationStack { QuickTimeEditor(request: request) }
        }
        .onAppear {
            #if DEBUG
            print("[WorkoutTimer] Home appeared")
            #endif
        }
    }

    private func panel(width: CGFloat, showTimes: Bool, showWorkouts: Bool) -> some View {
        let inset: CGFloat = width < 370 ? 10 : 18
        let content = max(0, min(width, 960) - 2 * inset)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if showTimes {
                    QuickTimesSection(editor: $editor, width: content)
                }
                if showWorkouts { workouts(width: content) }
            }
            .padding(.horizontal, inset)
            .padding(.top, 0)
            .padding(.bottom, 18)
            .frame(maxWidth: 960)
            .frame(maxWidth: .infinity)
        }
    }

    private func workouts(width: CGFloat) -> some View {
        let columns = typeSize.isAccessibilitySize || width < 260 ? 1 : (width >= 570 ? 3 : 2)
        return VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns), spacing: 12) {
                ForEach([Kind.basic, .tabata, .hiit, .emom, .run, .circuit]) { kind in
                    Button {
                        store.open(store.standardWorkout(kind), standard: true)
                    } label: {
                        VStack(spacing: 7) {
                            Image(systemName: kind.symbol).font(.system(size: width >= 600 ? 40 : 32, weight: .semibold)).foregroundStyle(kind.tint)
                            Text(kind == .run ? "Run/walk" : kind.rawValue).font(.headline.bold()).foregroundStyle(.primary)
                                .multilineTextAlignment(.center)
                        }.frame(maxWidth: .infinity, minHeight: width >= 600 ? 122 : 90)
                            .background(kind.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 19))
                    }.buttonStyle(.plain)
                }
            }
            NavigationLink {
                Builder(workout: store.standardWorkout(.custom), standardTimer: true)
            } label: {
                HStack {
                    Image(systemName: Kind.custom.symbol).foregroundStyle(Color.brand)
                    Text("Custom intervals").font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(Color.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain)
            if !store.data.library.filter(\.favourite).isEmpty {
                Text("Favourites").font(.title2.bold())
                ForEach(store.data.library.filter(\.favourite)) { w in
                    Button { store.open(w) } label: { WorkoutRow(workout: w) }.buttonStyle(.plain)
                }
            }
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


struct HomeAccessBadge: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        if !store.entitlementChecked {
            capsule(tint: .brand) {
                ProgressView().controlSize(.mini)
                Text("Checking")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Checking lifetime access")
            .accessibilityIdentifier("home.accessBadge")
        } else if store.isPro {
            // Paid access is a status indicator, not an upgrade button.
            capsule(tint: .green) {
                Image(systemName: "checkmark.seal.fill")
                Text("Pro")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Pro, lifetime access purchased")
            .accessibilityIdentifier("home.accessBadge")
        } else {
            Button {
                guard store.entitlementChecked, !store.isPro else { return }
                store.openUpgrade()
            } label: {
                capsule(tint: .brand) {
                    Text("GoPro")
                    Image(systemName: "chevron.right").font(.caption2.bold())
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("GoPro, \(store.trialRemaining) of 10 free workouts left")
            .accessibilityHint("View the one-time upgrade and remaining free workouts")
            .accessibilityIdentifier("home.accessBadge")
        }
    }

    private func capsule<Content: View>(tint: Color, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 4, content: content)
            .font(.caption2.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(minHeight: 24)
            .foregroundStyle(tint)
            .background(tint.opacity(0.10), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.25)))
            // Keep the capsule visually compact and the GoPro touch target at least 44 points.
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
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
                            Text("All features included in your first 10 completed workouts. Then pay once for lifetime unlimited workouts.")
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
                    if let notice = store.restoreNotice ?? store.purchaseNotice {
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
