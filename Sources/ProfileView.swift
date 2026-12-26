import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var store: Store
    @State private var confirmReset = false
    @State private var confirmLogout = false
    @State private var showPulse = false
    @State private var deleting = false
    @State private var tick = false
    @State private var imperial = Units.imperial

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        AvatarView(url: store.db.profile.avatarURL, name: store.db.profile.name.isEmpty ? store.login : store.db.profile.name, size: 88)
                            .overlay(Circle().strokeBorder(Theme.accent.opacity(0.35), lineWidth: 3).padding(-6))
                        VStack(spacing: 5) {
                            Text((store.db.profile.name.isEmpty ? L("Без имени") : store.db.profile.name).uppercased())
                                .font(F.title).foregroundStyle(Theme.text)
                                .lineLimit(1).minimumScaleFactor(0.6)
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
                    FormHeader(L("Часы и браслет"))
                } footer: {
                    Text(L("После подключения внизу появится вкладка «Тело»: сон, нагрузка, восстановление."))
                }
                .listRowBackground(Theme.card)
                .sheet(isPresented: $showPulse) { PulseSheet().environmentObject(store) }

                Section {
                    AppearancePicker()
                        .padding(.vertical, 6)
                    LanguagePicker()
                        .padding(.vertical, 6)
                    Picker(L("Единицы"), selection: $imperial) {
                        Text(L("кг, см, км")).tag(false)
                        Text(L("фунты, футы, мили")).tag(true)
                    }
                    .onChange(of: imperial) { v in Units.imperial = v; store.db.profile.imperial = v }
                }
                .listRowBackground(Theme.card)

                Section {
                    Toggle(L("Напоминать о тренировке"), isOn: Binding(
                        get: { store.db.profile.remindersOff != true },
                        set: { store.db.profile.remindersOff = !$0; Reminders.requestAndSchedule(profile: store.db.profile) }))
                    if store.db.profile.remindersOff != true {
                        DatePicker(L("Время"), selection: Binding(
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
                                    Text([L("Пн"), L("Вт"), L("Ср"), L("Чт"), L("Пт"), L("Сб"), L("Вс")][d])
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
                    FormHeader(L("Тренировки"))
                } footer: {
                    Text(L("Время берётся по часовому поясу телефона. Если дни не выбраны — напоминаю каждый день."))
                }
                .listRowBackground(Theme.card)

                Section {
                    normRow(L("Калории"), LF("{0} ккал", "\(fmt(store.calorieGoal))"), Theme.kcal)
                    normRow(L("Белки"), LF("{0} г", "\(fmt(store.proteinGoal))"), Theme.protein)
                    normRow(L("Жиры"), LF("{0} г", "\(fmt(store.fatGoal))"), Theme.fat)
                    normRow(L("Углеводы"), LF("{0} г", "\(fmt(store.carbsGoal))"), Theme.carbs)
                    normRow(L("Обмен веществ (BMR)"), LF("{0} ккал", "\(fmt(store.bmr))"), Theme.text2)
                    normRow(L("Поддержание веса"), LF("{0} ккал", "\(fmt(store.tdee))"), Theme.text2)
                } header: {
                    FormHeader(L("Моя норма в день"))
                } footer: {
                    Text(normExplain)
                }
                .listRowBackground(Theme.card)

                Section(header: FormHeader(L("Профиль"))) {
                    TextField(L("Имя"), text: $store.db.profile.name)
                    Picker(L("Пол"), selection: $store.db.profile.sex) {
                        ForEach(Sex.allCases) { Text($0.title).tag($0) }
                    }
                    Stepper(LF("Год рождения: {0}", "\(String(store.db.profile.birthYear))"), value: $store.db.profile.birthYear, in: 1940...2015)
                    FieldRow(title: L("Рост"), value: Units.length($store.db.profile.heightCm), unit: Units.lengthUnit)
                }
                .listRowBackground(Theme.card)

                Section {
                    Picker(L("Цель"), selection: $store.db.profile.goal) {
                        ForEach(Goal.allCases) { Text($0.title).tag($0) }
                    }
                    FieldRow(title: L("Желаемый вес"), value: Units.weight($store.db.profile.goalWeight), unit: Units.weightUnit)
                    Picker(L("Активность"), selection: $store.db.profile.activity) {
                        ForEach(Activity.allCases) { Text($0.title).tag($0) }
                    }
                    FieldRow(title: L("Норма воды"), value: $store.db.profile.waterGoalMl, unit: L("мл"), integer: true)
                    FieldRow(title: L("Цель по шагам"), value: Binding(
                        get: { store.db.profile.stepsGoal ?? 10000 },
                        set: { store.db.profile.stepsGoal = $0 > 0 ? $0 : nil }), unit: L("шагов"), integer: true)
                    Toggle(L("Калории от шагов в «Сожжено»"), isOn: Binding(
                        get: { store.db.profile.countSteps != false },
                        set: { store.db.profile.countSteps = $0 }))
                } header: {
                    FormHeader(L("Цель"))
                } footer: {
                    Text(store.isTeen
                         ? L("Норма: формула Миффлина — Сан-Жеора × обычная активность. Шаги сверх обычного, тренировки и расход с часов считаются как сожжённое и частично добавляются к норме. До 18 лет организм растёт, поэтому дефицит не больше 10%.")
                         : L("Норма: формула Миффлина — Сан-Жеора × обычная активность. Шаги сверх обычного, тренировки и расход с часов считаются как сожжённое и частично добавляются к норме. Похудение: −20%, но не больше 600 ккал. Набор: +10%, но не больше 300 ккал."))
                }
                .listRowBackground(Theme.card)

                Section {
                    FieldRow(title: L("Калории"), value: $store.db.profile.customKcal, unit: L("ккал"), integer: true)
                    FieldRow(title: L("Белки"), value: ownBinding(\.customProtein), unit: L("г"), integer: true)
                    FieldRow(title: L("Жиры"), value: ownBinding(\.customFat), unit: L("г"), integer: true)
                    FieldRow(title: L("Углеводы"), value: ownBinding(\.customCarbs), unit: L("г"), integer: true)
                    if store.hasOwnTargets {
                        Button(role: .destructive) { store.resetOwnTargets() } label: {
                            Label(L("Вернуть расчёт приложения"), systemImage: "arrow.counterclockwise")
                        }
                    }
                } header: {
                    FormHeader(L("Свои нормы"))
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(LF("Впиши свои цифры — они заменят расчёт. 0 или пусто — считает приложение (сейчас это {0} ккал). Если вписать только калории, БЖУ подстроятся сами. Если вписать белки, жиры и углеводы — калории посчитаются из них.", "\(fmt(store.autoKcal))"))
                        if store.ownKcalTooLow {
                            Text(store.isTeen
                                 ? LF("До 18 лет минимум — {0} ккал.", "\(fmt(store.minKcal))")
                                 : LF("Это меньше {0} ккал — очень низкая норма.", "\(fmt(store.warnKcal))"))
                                .foregroundStyle(Theme.bad)
                        }
                    }
                }
                .listRowBackground(Theme.card)

                Section {
                    Button {
                        Task { await store.syncNow() }
                    } label: {
                        Label(L("Синхронизировать сейчас"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    Button(role: .destructive) { confirmLogout = true } label: {
                        Label(L("Выйти из аккаунта"), systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } header: {
                    FormHeader(L("Аккаунт"))
                } footer: {
                    Text(L("Все данные хранятся на сервере Flante. На новом телефоне просто войди под своим логином."))
                }
                .listRowBackground(Theme.card)

                Section {
                    Button {
                        store.db.onboarded = false
                    } label: {
                        Label(L("Пройти анкету заново"), systemImage: "arrow.counterclockwise")
                    }
                    Button(L("Стереть все данные"), role: .destructive) { confirmReset = true }
                    Button(L("Удалить аккаунт"), role: .destructive) { deleting = true }
                } footer: {
                    Text(L("Удаление аккаунта стирает на сервере профиль, тренировки, еду, вес, сон, пульс, фото и копии. Вернуть их нельзя."))
                }
                .listRowBackground(Theme.card)
                .sheet(isPresented: $deleting) { DeleteAccountSheet().environmentObject(store) }

                Section {
                    Toggle(L("ИИ: тренер и фото еды"), isOn: Binding(get: { AIConsent.given }, set: { AIConsent.given = $0; tick.toggle() }))
                    Link(destination: URL(string: "https://umkh7.com/fit/privacy" + (Lang.isRu ? "" : "-en") + ".html")!) { Label(L("Политика конфиденциальности"), systemImage: "hand.raised.fill") }
                } header: {
                    FormHeader(L("Приватность"))
                } footer: {
                    Text(L("Когда ИИ включён, твои сообщения тренеру и фото еды отправляются сервисам ИИ (Google, OpenAI), напрямую или через посредника. Пульс, сон и другие данные «Здоровья» им не отправляются.") + (tick ? "" : ""))
                }
                .listRowBackground(Theme.card)

                Section {
                    Text("Flante " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")).font(.caption).foregroundStyle(Theme.text3)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            .darkForm()
            .keyboardDoneButton()
            .navigationTitle(L("Настройки"))
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(L("Стереть все записи? Это удалит их и с сервера."), isPresented: $confirmReset, titleVisibility: .visible) {
                Button(L("Стереть"), role: .destructive) { store.resetAll() }
            }
            .confirmationDialog(L("Выйти из аккаунта?"), isPresented: $confirmLogout, titleVisibility: .visible) {
                Button(L("Выйти"), role: .destructive) { Task { await store.signOut() } }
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
            HStack(spacing: 4) { ProgressView().scaleEffect(0.6); Text(L("Синхронизация…")) }
                .font(.caption).foregroundStyle(Theme.text2)
        case .ok(let date):
            Label(LF("Сохранено в {0}", "\(DF.string(date, "HH:mm"))"), systemImage: "checkmark.icloud.fill")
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
            ? L("До 18 лет норму считаем по официальным формулам для подростков (NASEM, 2023) — в них заложена энергия на рост.")
            : L("Норму считаем по формуле Миффлина — Сан Жеора с учётом твоей активности без тренировок.")
        let g: String
        switch goal {
        case .lose: g = store.isTeen ? L(" Для похудения −10%, мягко: организм ещё растёт.") : L(" Для похудения −20% (не больше 600 ккал).")
        case .gain: g = L(" Для набора +10% (не больше 300 ккал).")
        case .maintain: g = ""
        }
        let p = store.trainsRegularly ? L(" Белок с запасом — ты тренируешься.") : L(" Начнёшь тренироваться регулярно — белок поднимется.")
        return base + g + p + L(" Тренировки и шаги добавляются к норме за день отдельно.")
    }

    private func normRow(_ title: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).font(.body.weight(.bold)).foregroundStyle(color)
        }
    }
}

