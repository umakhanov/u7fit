import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var store: Store
    @State private var confirmReset = false
    @State private var confirmLogout = false
    @State private var showPulse = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 10) {
                        ZStack {
                            Circle().fill(Theme.accent).frame(width: 78, height: 78)
                            Text(initials).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(Theme.onAccent)
                        }
                        .overlay(Circle().strokeBorder(Theme.accent.opacity(0.35), lineWidth: 4).padding(-6))
                        VStack(spacing: 4) {
                            Text(store.db.profile.name.isEmpty ? "Без имени" : store.db.profile.name)
                                .font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(Theme.text)
                            Text("@\(store.login)").font(F.sub).foregroundStyle(Theme.text2)
                            syncBadge
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }

                Section {
                    PulseSettingsRow { showPulse = true }
                } header: {
                    Text("Часы и браслет")
                } footer: {
                    Text("После подключения внизу появится вкладка «Тело»: сон, нагрузка, восстановление.")
                }
                .listRowBackground(Theme.card)
                .sheet(isPresented: $showPulse) { PulseSheet().environmentObject(store) }

                Section {
                    AppearancePicker()
                        .padding(.vertical, 6)
                }
                .listRowBackground(Theme.card)

                Section {
                    Toggle("Напоминать о тренировке", isOn: Binding(
                        get: { store.db.profile.remindersOff != true },
                        set: { store.db.profile.remindersOff = !$0; Reminders.requestAndSchedule(profile: store.db.profile) }))
                    if store.db.profile.remindersOff != true {
                        DatePicker("Время", selection: Binding(
                            get: {
                                Calendar.current.date(bySettingHour: store.db.profile.trainingHour ?? 22,
                                                      minute: store.db.profile.trainingMinute ?? 0, second: 0, of: Date()) ?? Date()
                            },
                            set: { d in
                                store.db.profile.trainingHour = Calendar.current.component(.hour, from: d)
                                store.db.profile.trainingMinute = Calendar.current.component(.minute, from: d)
                                Reminders.requestAndSchedule(profile: store.db.profile)
                            }), displayedComponents: .hourAndMinute)
                        HStack(spacing: 6) {
                            ForEach(0..<7, id: \.self) { d in
                                let on = (store.db.profile.trainingDays ?? []).contains(d)
                                Button {
                                    var days = Set(store.db.profile.trainingDays ?? [])
                                    if on { days.remove(d) } else { days.insert(d) }
                                    store.db.profile.trainingDays = days.sorted()
                                    Reminders.requestAndSchedule(profile: store.db.profile)
                                } label: {
                                    Text(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"][d])
                                        .font(.caption.weight(.bold))
                                        .frame(maxWidth: .infinity, minHeight: 34)
                                        .background(RoundedRectangle(cornerRadius: 9).fill(on ? Theme.accent : Theme.card2))
                                        .foregroundStyle(on ? Theme.onAccent : Theme.text2)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } header: {
                    Text("Тренировки")
                } footer: {
                    Text("Время берётся по часовому поясу телефона. Если дни не выбраны — напоминаю каждый день.")
                }
                .listRowBackground(Theme.card)

                Section {
                    normRow("Калории", "\(fmt(store.calorieGoal)) ккал", Theme.kcal)
                    normRow("Белки", "\(fmt(store.proteinGoal)) г", Theme.protein)
                    normRow("Жиры", "\(fmt(store.fatGoal)) г", Theme.fat)
                    normRow("Углеводы", "\(fmt(store.carbsGoal)) г", Theme.carbs)
                    normRow("Обмен веществ (BMR)", "\(fmt(store.bmr)) ккал", Theme.text2)
                    normRow("Поддержание веса", "\(fmt(store.tdee)) ккал", Theme.text2)
                } header: {
                    Text("Моя норма в день")
                } footer: {
                    Text(normExplain)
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
                        get: { store.db.profile.countSteps != false },
                        set: { store.db.profile.countSteps = $0 }))
                } header: {
                    Text("Цель")
                } footer: {
                    Text(store.isTeen
                         ? "Норма: формула Миффлина — Сан-Жеора × обычная активность. Шаги сверх обычного, тренировки и расход с часов считаются как сожжённое и частично добавляются к норме. До 18 лет организм растёт, поэтому дефицит не больше 10%."
                         : "Норма: формула Миффлина — Сан-Жеора × обычная активность. Шаги сверх обычного, тренировки и расход с часов считаются как сожжённое и частично добавляются к норме. Похудение: −20%, но не больше 600 ккал. Набор: +10%, но не больше 300 ккал.")
                }
                .listRowBackground(Theme.card)

                Section {
                    FieldRow(title: "Калории", value: $store.db.profile.customKcal, unit: "ккал", integer: true)
                    FieldRow(title: "Белки", value: ownBinding(\.customProtein), unit: "г", integer: true)
                    FieldRow(title: "Жиры", value: ownBinding(\.customFat), unit: "г", integer: true)
                    FieldRow(title: "Углеводы", value: ownBinding(\.customCarbs), unit: "г", integer: true)
                    if store.hasOwnTargets {
                        Button(role: .destructive) { store.resetOwnTargets() } label: {
                            Label("Вернуть расчёт приложения", systemImage: "arrow.counterclockwise")
                        }
                    }
                } header: {
                    Text("Свои нормы")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Впиши свои цифры — они заменят расчёт. 0 или пусто — считает приложение (сейчас это \(fmt(store.autoKcal)) ккал). Если вписать только калории, БЖУ подстроятся сами. Если вписать белки, жиры и углеводы — калории посчитаются из них.")
                        if store.ownKcalTooLow {
                            Text(store.isTeen
                                 ? "До 18 лет минимум — \(fmt(store.minKcal)) ккал."
                                 : "Это меньше \(fmt(store.warnKcal)) ккал — очень низкая норма.")
                                .foregroundStyle(Theme.bad)
                        }
                    }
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
                    Text("Все данные хранятся на сервере Flante. На новом телефоне просто войди под своим логином.")
                }
                .listRowBackground(Theme.card)

                Section {
                    Button {
                        store.db.onboarded = false
                    } label: {
                        Label("Пройти анкету заново", systemImage: "arrow.counterclockwise")
                    }
                    Button("Стереть все данные", role: .destructive) { confirmReset = true }
                }
                .listRowBackground(Theme.card)

                Section {
                    Text("Flante · версия 3.3").font(.caption).foregroundStyle(Theme.text3)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            .darkForm()
            .keyboardDoneButton()
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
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

    private func ownBinding(_ key: WritableKeyPath<Profile, Double?>) -> Binding<Double> {
        Binding(get: { store.db.profile[keyPath: key] ?? 0 },
                set: { store.db.profile[keyPath: key] = $0 > 0 ? $0 : nil })
    }

    private var normExplain: String {
        let goal = store.db.profile.goal
        let base = store.isTeen
            ? "До 18 лет норму считаем по официальным формулам для подростков (NASEM, 2023) — в них заложена энергия на рост."
            : "Норму считаем по формуле Миффлина — Сан Жеора с учётом твоей активности без тренировок."
        let g: String
        switch goal {
        case .lose: g = store.isTeen ? " Для похудения −10%, мягко: организм ещё растёт." : " Для похудения −20% (не больше 600 ккал)."
        case .gain: g = " Для набора +10% (не больше 300 ккал)."
        case .maintain: g = ""
        }
        let p = store.trainsRegularly ? " Белок с запасом — ты тренируешься." : " Начнёшь тренироваться регулярно — белок поднимется."
        return base + g + p + " Тренировки и шаги добавляются к норме за день отдельно."
    }

    private func normRow(_ title: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).font(.body.weight(.bold)).foregroundStyle(color)
        }
    }
}

