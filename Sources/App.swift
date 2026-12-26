import SwiftUI

@main
struct FlanteApp: App {
    @StateObject private var store = Store()
    @StateObject private var steps = StepsManager()
    @ObservedObject private var theme = ThemeSettings.shared

    init() {
        URLCache.shared = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 200 * 1024 * 1024)
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 34, weight: .bold)]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
    }

    var body: some Scene {
        WindowGroup {
            root
                .id(theme.key)                       // rebuild everything when the look changes
                .environmentObject(store)
                .environmentObject(steps)
                .preferredColorScheme(theme.mode == .dark ? .dark : .light)
                .environment(\.locale, DF.ru)
                .tint(Theme.accent)
                .foregroundStyle(Theme.text)
        }
    }
}

private extension FlanteApp {
    @ViewBuilder var root: some View {
        #if DEBUG
        if Demo.on { DemoRoot().onAppear { if store.db.workouts.isEmpty { Demo.fill(store) } } } else { RootView() }
        #else
        RootView()
        #endif
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var steps: StepsManager
    @Environment(\.scenePhase) private var scenePhase
    @State private var splash = true

    var body: some View {
        ZStack {
            Group {
                if store.token == nil {
                    WelcomeView().transition(.opacity)
                } else if !store.db.onboarded {
                    OnboardingFlow().transition(.opacity)
                } else {
                    MainTabs().transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.35), value: store.token == nil)
            .animation(.easeInOut(duration: 0.35), value: store.db.onboarded)

            if splash {
                SplashView().transition(.opacity).zIndex(10)
            }
        }
        .onAppear {
            PulseManager.shared.start(store: store)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) {
                withAnimation(.easeOut(duration: 0.4)) { splash = false }
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                Task {
                    await store.pull()
                    if store.token != nil { steps.refresh(store: store); Task { await WhoopStore.shared.load(store) }; HealthManager.shared.syncIfEnabled(store: store) }
                }
            }
            if phase == .background { steps.stop(); store.saveNow(); WorkoutSession.shared.persist(); Task { await store.syncNow() } }
        }
    }
}

private struct TabBarSpaceKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
extension EnvironmentValues {
    var tabBarSpace: CGFloat {
        get { self[TabBarSpaceKey.self] }
        set { self[TabBarSpaceKey.self] = newValue }
    }
}

/// Gives a ScrollView room at the bottom so its last card clears the docked tab bar.
struct TabBarRoom: ViewModifier {
    @Environment(\.tabBarSpace) private var space
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: space > 0 ? space + 12 : 0).allowsHitTesting(false)
        }
    }
}
extension View { func tabBarRoom() -> some View { modifier(TabBarRoom()) } }

/// App-wide navigation flags (e.g. open the coach from any screen).
final class AppNav: ObservableObject {
    static let shared = AppNav()
    @Published var showCoach = false
    /// Text to pre-fill (and send) when the coach opens.
    var coachDraft: String? = nil
    /// Text to put in the input box (not sent) when the coach opens.
    var coachPrefill: String? = nil
    /// Workout the coach should extend (opened from a workout's page).
    var coachWorkoutID: UUID? = nil
}

struct MainTabs: View {
    @State private var barH: CGFloat = 64
    @EnvironmentObject var store: Store
    @ObservedObject private var session = WorkoutSession.shared
    @ObservedObject private var nav = AppNav.shared
    @ObservedObject private var pulse = PulseManager.shared
    @ObservedObject private var health = HealthManager.shared
    @ObservedObject private var whoop = WhoopStore.shared
    @State private var tab = min(ThemeSettings.shared.lastTab, 3)
    @State private var keyboard = false

    private var showBody: Bool { true }
    private var showBanner: Bool { session.active && !session.showScreen }

    var body: some View {
        Group {
            if #available(iOS 26, *) { glassTabs } else { classicTabs }
        }
        .fullScreenCover(isPresented: $session.showScreen) { WorkoutSessionView().environmentObject(store) }
        .sheet(isPresented: Binding(get: { session.hasResults && !session.showScreen }, set: { if !$0 { session.clearResults() } })) {
            if let w = session.summary {
                WorkoutSummarySheet(workout: w, records: session.newRecords, rankUps: session.rankUps).environmentObject(store)
            } else {
                RecordsSheet(records: session.newRecords, rankUps: session.rankUps)
            }
        }
        .fullScreenCover(isPresented: $nav.showCoach) { CoachView().environmentObject(store) }
        .onChange(of: store.db.workouts) { _ in
            // edited a saved workout (more sets, other weight, deleted one) → the rank may move either way
            let ch = RankWatcher.shared.check(store)
            if !ch.isEmpty && !session.showScreen && (session.newRecords.isEmpty || session.summary != nil) { session.rankUps = ch }
        }
        .onAppear {
            RankWatcher.shared.prime(store)
            Task { await WhoopStore.shared.load(store) }
            Reminders.schedule(profile: store.db.profile)
            session.restoreIfNeeded(store: store)
        }
        .onChange(of: tab) { t in ThemeSettings.shared.lastTab = min(t, 3) }
        .onChange(of: showBody) { on in if !on && tab == 4 { tab = 3 } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboard = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboard = false }
        }
    }

    /// iOS 26+: Apple's own Liquid Glass tab bar — glass capsule, the lens follows your finger
    /// when you press and slide between tabs, exactly like the system apps.
    @available(iOS 26, *)
    private var glassTabs: some View {
        TabView(selection: $tab) {
            DashboardView(tab: $tab).environment(\.tabBarSpace, bannerSpace)
                .tabItem { Label(L("Сегодня"), systemImage: "circle.grid.2x2.fill") }.tag(0)
            FoodView().environment(\.tabBarSpace, bannerSpace)
                .tabItem { Label(L("Питание"), systemImage: "fork.knife") }.tag(1)
            WorkoutsView().environment(\.tabBarSpace, bannerSpace)
                .tabItem { Label(L("Тренировки"), systemImage: "figure.strengthtraining.traditional") }.tag(2)
            if showBody {
                BodyView().environment(\.tabBarSpace, bannerSpace)
                    .tabItem { Label(L("Тело"), systemImage: "heart.fill") }.tag(4)
            }
            AthleteView().environment(\.tabBarSpace, bannerSpace)
                .tabItem { Label(L("Профиль"), systemImage: "person.fill") }.tag(3)
        }
        .tint(Theme.accent)
        .overlay(alignment: .bottom) {
            if showBanner && !keyboard {
                SessionBanner()
                    .padding(.bottom, 62)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .top) { StatusBarCover() }
        .animation(Motion.smooth, value: showBanner)
    }

    private var bannerSpace: CGFloat { showBanner ? 64 : 0 }

    /// iOS 16–18: our own floating bar.
    private var classicTabs: some View {
        let space = keyboard ? 0 : max(barH, 60)
        return TabView(selection: $tab) {
            DashboardView(tab: $tab).toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, space).tag(0)
            FoodView().toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, space).tag(1)
            WorkoutsView().toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, space).tag(2)
            AthleteView().toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, space).tag(3)
            BodyView().toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, space).tag(4)
        }
        .overlay(alignment: .bottom) {
            if !keyboard {
                VStack(spacing: 8) {
                    if session.active && !session.showScreen {
                        SessionBanner().transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    FlanteTabBar(tab: $tab, showBody: showBody)
                }
                .background(GeometryReader { g in
                    Color.clear
                        .onAppear { barH = g.size.height }
                        .onChange(of: g.size.height) { barH = $0 }
                })
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .top) {
            // solid strip under the status bar so scrolled content never runs into the clock
            StatusBarCover()
        }
    }
}

/// Opaque strip exactly as tall as the status bar, so scrolled content never runs under the clock.
struct StatusBarCover: View {
    var body: some View {
        GeometryReader { g in
            Theme.bg.opacity(0.97)
                .frame(height: g.safeAreaInsets.top)
                .offset(y: -g.safeAreaInsets.top)
        }
        .frame(height: 0)
        .allowsHitTesting(false)
    }
}
