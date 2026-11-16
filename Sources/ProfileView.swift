import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var store: Store
    @State private var confirmReset = false
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(Theme.accentGradient).frame(width: 64, height: 64)
                            Text(initials).font(.title2.weight(.heavy)).foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(store.db.profile.name.isEmpty ? "Без имени" : store.db.profile.name).font(.title3.bold())
                            Text("@\(store.login)").font(.subheadline).foregroundStyle(Theme.text2)
                            syncBadge
                        }
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }

                Section("Моя норма в день") {
                    normRow("Калории", "\(fmt(store.calorieGoal)) ккал", Theme.kcal)
                    normRow("Белки", "\(fmt(store.proteinGoal)) г", Theme.protein)
                    normRow("Жиры", "\(fmt(store.fatGoal)) г", Theme.fat)
                    normRow("Углеводы", "\(fmt(store.carbsGoal)) г", Theme.carbs)
                    normRow("Обмен веществ (BMR)", "\(fmt(store.bmr)) ккал", Theme.text2)
                    normRow("С учётом активности", "\(fmt(store.tdee)) ккал", Theme.text2)
                }
                .listRowBackground(Theme.card)

                Section("Профиль") {
                    TextField("Имя", text: $store.db.profile.name)
                    Picker("Пол", selection: $store.db.profile.sex) {
                        ForEach(Sex.allCases) { Text($0.title).tag($0) }
                    }
                    Stepper("Год рождения: \(String(store.db.profile.birthYear))", value: $store.db.profile.birthYear, in: 1940...2015)
                    FieldRow(title: "Рост", value: $store.db.profile.heightCm, unit: "см")
                }
                .listRowBackground(Theme.card)

                Section {
                    Picker("Цель", selection: $store.db.profile.goal) {
                        ForEach(Goal.allCases) { Text($0.title).tag($0) }
                    }
                    FieldRow(title: "Желаемый вес", value: $store.db.profile.goalWeight, unit: "кг")
                    Picker("Активность", selection: $store.db.profile.activity) {
                        ForEach(Activity.allCases) { Text($0.title).tag($0) }
                    }
                    FieldRow(title: "Норма воды", value: $store.db.profile.waterGoalMl, unit: "мл", integer: true)
                    FieldRow(title: "Цель по шагам", value: Binding(
                        get: { store.db.profile.stepsGoal ?? 10000 },
                        set: { store.db.profile.stepsGoal = $0 > 0 ? $0 : nil }), unit: "шагов", integer: true)
                    Toggle("Калории от шагов в «Сожжено»", isOn: Binding(
                        get: { store.db.profile.countSteps == true },
                        set: { store.db.profile.countSteps = $0 }))
                    FieldRow(title: "Своя норма ккал", value: $store.db.profile.customKcal, unit: "ккал", integer: true)
                } header: {
                    Text("Цель")
                } footer: {
                    Text("Норма считается по формуле Миффлина — Сан-Жеора от твоего последнего веса. Если впишешь «Свою норму ккал», будет использоваться она (0 — авто).")
                }
                .listRowBackground(Theme.card)

                Section {
                    Button {
                        Task { await store.syncNow() }
                    } label: {
                        Label("Синхронизировать сейчас", systemImage: "arrow.triangle.2.circlepath")
                    }
                    Button(role: .destructive) { confirmLogout = true } label: {
                        Label("Выйти из аккаунта", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } header: {
                    Text("Аккаунт")
                } footer: {
                    Text("Все данные хранятся на сервере U7. На новом телефоне просто войди под своим логином.")
                }
                .listRowBackground(Theme.card)

                Section {
                    Button("Стереть все данные", role: .destructive) { confirmReset = true }
                }
                .listRowBackground(Theme.card)

                Section {
                    Text("U7 Fit · версия 1.4").font(.caption).foregroundStyle(Theme.text3)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            .darkForm()
            .keyboardDoneButton()
            .navigationTitle("Профиль")
            .confirmationDialog("Стереть все записи? Это удалит их и с сервера.", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Стереть", role: .destructive) { store.resetAll() }
            }
            .confirmationDialog("Выйти из аккаунта?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Выйти", role: .destructive) { Task { await store.signOut() } }
            }
        }
    }

    private var initials: String {
        let n = store.db.profile.name.isEmpty ? store.login : store.db.profile.name
        return String(n.prefix(1)).uppercased()
    }

    @ViewBuilder
    private var syncBadge: some View {
        switch store.syncStatus {
        case .idle:
            EmptyView()
        case .syncing:
            HStack(spacing: 4) { ProgressView().scaleEffect(0.6); Text("Синхронизация…") }
                .font(.caption).foregroundStyle(Theme.text2)
        case .ok(let date):
            Label("Сохранено в \(DF.string(date, "HH:mm"))", systemImage: "checkmark.icloud.fill")
                .font(.caption).foregroundStyle(Theme.good)
        case .error(let msg):
            Label(msg, systemImage: "exclamationmark.icloud.fill")
                .font(.caption).foregroundStyle(Theme.fat)
        }
    }

    private func normRow(_ title: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).font(.body.weight(.bold)).foregroundStyle(color)
        }
    }
}

struct LoginView: View {
    @EnvironmentObject var store: Store
    @State private var login = ""
    @State private var password = ""
    @State private var error: String? = nil
    @State private var loading = false
    @State private var glow = false
    @FocusState private var focus: Int?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            Circle().fill(Theme.accent.opacity(0.5)).frame(width: 340).blur(radius: 130)
                .offset(x: glow ? -100 : -40, y: glow ? -300 : -240)
            Circle().fill(Theme.accent2.opacity(0.4)).frame(width: 300).blur(radius: 130)
                .offset(x: glow ? 140 : 80, y: glow ? -160 : -230)

            VStack(spacing: 26) {
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(Theme.accentGradient)
                        .frame(width: 104, height: 104)
                        .shadow(color: Theme.accent.opacity(0.7), radius: 30)
                    Text("U7").font(.system(size: 44, weight: .black, design: .rounded)).foregroundStyle(.white)
                }
                VStack(spacing: 6) {
                    Text("U7 Fit").font(.system(size: 36, weight: .heavy, design: .rounded))
                    Text("Питание · Тренировки · Вес").font(.subheadline).foregroundStyle(Theme.text2)
                }

                VStack(spacing: 12) {
                    field(icon: "person.fill") {
                        TextField("Логин", text: $login)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.username)
                            .focused($focus, equals: 0)
                            .submitLabel(.next)
                            .onSubmit { focus = 1 }
                    }
                    field(icon: "lock.fill") {
                        SecureField("Пароль", text: $password)
                            .textContentType(.password)
                            .focused($focus, equals: 1)
                            .submitLabel(.go)
                            .onSubmit { submit() }
                    }
                    if let error {
                        Text(error).font(.footnote.weight(.semibold)).foregroundStyle(Theme.bad)
                            .transition(.opacity)
                    }
                }

                Button(action: submit) {
                    ZStack {
                        if loading { ProgressView().tint(.white) } else { Text("Войти").font(.headline) }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Theme.accentGradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: Theme.accent.opacity(0.45), radius: 14, y: 6)
                }
                .disabled(loading || login.isEmpty || password.isEmpty)
                .opacity(login.isEmpty || password.isEmpty ? 0.6 : 1)

                Spacer()
                Text("Данные синхронизируются с сервером U7").font(.caption).foregroundStyle(Theme.text3)
            }
            .padding(.horizontal, 24)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    private func field<C: View>(icon: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.text2).frame(width: 20)
            content()
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.stroke))
    }

    private func submit() {
        guard !login.isEmpty, !password.isEmpty, !loading else { return }
        hideKeyboard()
        loading = true
        error = nil
        Task {
            do {
                try await store.signIn(login: login.trimmingCharacters(in: .whitespaces), password: password)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                withAnimation { self.error = error.localizedDescription }
            }
            loading = false
        }
    }
}
