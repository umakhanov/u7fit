import SwiftUI

@main
struct U7FitApp: App {
    @StateObject private var store = Store()
    @StateObject private var steps = StepsManager()

    init() {
        let tab = UITabBarAppearance()
        tab.configureWithDefaultBackground()
        tab.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        tab.backgroundColor = UIColor(red: 0.035, green: 0.035, blue: 0.06, alpha: 0.75)
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        nav.titleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(steps)
                .preferredColorScheme(.dark)
                .environment(\.locale, DF.ru)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var steps: StepsManager
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if store.token == nil {
                LoginView().transition(.opacity)
            } else {
                MainTabs().transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: store.token == nil)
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

struct MainTabs: View {
    @EnvironmentObject var store: Store
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            DashboardView(tab: $tab)
                .tabItem { Label("Главная", systemImage: "square.grid.2x2.fill") }
                .tag(0)
            FoodView()
                .tabItem { Label("Питание", systemImage: "fork.knife") }
                .tag(1)
            WorkoutsView()
                .tabItem { Label("Тренировки", systemImage: "dumbbell.fill") }
                .tag(2)
            WeightView()
                .tabItem { Label("Вес", systemImage: "scalemass.fill") }
                .tag(3)
            ProfileView()
                .tabItem { Label("Профиль", systemImage: "person.crop.circle.fill") }
                .tag(4)
        }
        .fullScreenCover(isPresented: Binding(get: { !store.db.onboarded }, set: { _ in })) {
            OnboardingView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .environment(\.locale, DF.ru)
        }
    }
}

struct OnboardingView: View {
    @EnvironmentObject var store: Store
    @State private var profile = Profile()
    @State private var weight: Double = 75

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 14) {
                        ZStack {
                            Circle().fill(Theme.accentGradient).frame(width: 92, height: 92)
                                .shadow(color: Theme.accent.opacity(0.6), radius: 24)
                            Text("U7").font(.system(size: 36, weight: .black, design: .rounded)).foregroundStyle(.white)
                        }
                        Text("U7 Fit").font(.largeTitle.bold())
                        Text("Питание, тренировки и вес — всё в одном месте. Заполни пару полей, и я посчитаю твою норму калорий и БЖУ.")
                            .font(.subheadline).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .listRowBackground(Color.clear)
                }

                Section("О тебе") {
                    TextField("Имя", text: $profile.name)
                    Picker("Пол", selection: $profile.sex) {
                        ForEach(Sex.allCases) { Text($0.title).tag($0) }
                    }
                    Stepper("Год рождения: \(String(profile.birthYear))", value: $profile.birthYear, in: 1940...2015)
                    FieldRow(title: "Рост", value: $profile.heightCm, unit: "см")
                    FieldRow(title: "Текущий вес", value: $weight, unit: "кг")
                }
                .listRowBackground(Theme.card)

                Section("Цель") {
                    Picker("Цель", selection: $profile.goal) {
                        ForEach(Goal.allCases) { Text($0.title).tag($0) }
                    }
                    FieldRow(title: "Желаемый вес", value: $profile.goalWeight, unit: "кг")
                    Picker("Активность", selection: $profile.activity) {
                        ForEach(Activity.allCases) { Text($0.title).tag($0) }
                    }
                }
                .listRowBackground(Theme.card)

                Section {
                    GradientButton(title: "Начать", icon: "arrow.right") {
                        store.db.profile = profile
                        if weight > 0 { store.addWeight(weight, date: Date()) }
                        store.db.onboarded = true
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
            .darkForm()
            .keyboardDoneButton()
        }
    }
}
