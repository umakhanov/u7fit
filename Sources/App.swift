import SwiftUI

@main
struct FlanteApp: App {
    @StateObject private var store = Store()
    @StateObject private var steps = StepsManager()
    @ObservedObject private var theme = ThemeSettings.shared

    init() {
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 34, weight: .heavy)]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
    }

    var body: some Scene {
        WindowGroup {
            RootView()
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
                withAnimation(.easeOut(duration: 0.4)) { splash = false }
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                Task {
                    await store.pull()
                    if store.token != nil { steps.refresh(store: store) }
                }
            }
            if phase == .background { Task { await store.syncNow() } }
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

struct MainTabs: View {
    @State private var barH: CGFloat = 64
    @EnvironmentObject var store: Store
    @ObservedObject private var session = WorkoutSession.shared
    @State private var tab = ThemeSettings.shared.lastTab
    @State private var keyboard = false

    var body: some View {
        TabView(selection: $tab) {
            DashboardView(tab: $tab).toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, keyboard ? 0 : max(barH, 60)).tag(0)
            FoodView().toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, keyboard ? 0 : max(barH, 60)).tag(1)
            CoachView(embedded: true).toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, keyboard ? 0 : max(barH, 60)).tag(2)
            WorkoutsView().toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, keyboard ? 0 : max(barH, 60)).tag(3)
            AthleteView().toolbar(.hidden, for: .tabBar).environment(\.tabBarSpace, keyboard ? 0 : max(barH, 60)).tag(4)
        }
        .overlay(alignment: .bottom) {
            if !keyboard {
                VStack(spacing: 8) {
                    if session.active && !session.showScreen {
                        SessionBanner().transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    FlanteTabBar(tab: $tab)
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
            // soft fade under the status bar so scrolled content doesn't clash with the clock
            LinearGradient(stops: [.init(color: Theme.bg, location: 0), .init(color: Theme.bg.opacity(0.9), location: 0.6), .init(color: Theme.bg.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 24)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
        .fullScreenCover(isPresented: $session.showScreen) { WorkoutSessionView() }
        .onAppear { Reminders.schedule(profile: store.db.profile) }
        .onChange(of: tab) { t in ThemeSettings.shared.lastTab = t }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboard = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboard = false }
        }
    }
}
