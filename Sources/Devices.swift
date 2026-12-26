import SwiftUI

// Watches, rings, bands and scales: what each one really passes to an iPhone, how to connect it and whether data is coming.
// Checked against makers' help pages and user reports in December 2026. Brand names are plain text, no logos.

enum Datum: String, CaseIterable, Identifiable {
    case pulse, sleep, stages, rest, hrv, resp, spo2, temp, steps, kcal, workouts, vo2, weight
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pulse: return L("Пульс за день")
        case .sleep: return L("Сон")
        case .stages: return L("Фазы сна")
        case .rest: return L("Пульс покоя")
        case .hrv: return L("Вариабельность")
        case .resp: return L("Дыхание во сне")
        case .spo2: return L("Кислород")
        case .temp: return L("Температура")
        case .steps: return L("Шаги")
        case .kcal: return L("Калории")
        case .workouts: return L("Тренировки")
        case .vo2: return L("VO₂ max")
        case .weight: return L("Вес")
        }
    }
    var icon: String {
        switch self {
        case .pulse: return "heart.fill"
        case .sleep: return "moon.fill"
        case .stages: return "chart.bar.xaxis"
        case .rest: return "bed.double.fill"
        case .hrv: return "waveform.path.ecg"
        case .resp: return "lungs.fill"
        case .spo2: return "drop.fill"
        case .temp: return "thermometer.medium"
        case .steps: return "figure.walk"
        case .kcal: return "flame.fill"
        case .workouts: return "dumbbell.fill"
        case .vo2: return "wind"
        case .weight: return "scalemass.fill"
        }
    }
}

struct Device: Identifiable, Equatable {
    enum Way { case health, bluetooth, whoop }
    enum Level { case yes, part, no }
    var id: String
    var name: String
    var icon: String
    var yes: [Datum]
    var part: [Datum] = []
    var ways: [Way] = [.health]
    var steps: [String] = []
    var note: String? = nil
    var works = true
    var match: [String] = []        // words in the name or bundle of the Health source
    func level(_ d: Datum) -> Level { yes.contains(d) ? .yes : (part.contains(d) ? .part : .no) }

    static func by(_ id: String) -> Device? { all.first { $0.id == id } }
    private static func share(_ app: String, _ path: String) -> [String] {
        [LF("Установи приложение {0} и дай часам или кольцу синхронизироваться.", app), LF("В нём открой: {0}. Включи все пункты.", path),
         L("Вернись сюда и нажми «Подключить „Здоровье“». В окне Apple включи всё.")]
    }

    static var all: [Device] { [
        Device(id: "apple", name: "Apple Watch", icon: "applewatch",
               yes: [.pulse, .sleep, .stages, .rest, .hrv, .resp, .steps, .kcal, .workouts, .vo2], part: [.spo2, .temp],
               steps: [L("Часы уже пишут всё в «Здоровье», настраивать их не нужно."), L("Нажми «Подключить „Здоровье“» и в окне Apple включи всё."), L("Чтобы был сон, спи в часах и включи «Отслеживать сон» в приложении Watch.")],
               note: L("Кислород и температура есть не во всех моделях и странах."), match: ["apple watch"]),
        Device(id: "whoop", name: "WHOOP", icon: "circle.dashed",
               yes: [.sleep, .rest, .resp, .workouts], part: [.pulse, .stages, .hrv, .spo2, .temp, .kcal], ways: [.health, .bluetooth, .whoop],
               steps: [L("В приложении WHOOP: Меню → Integrations → Apple Health. Включи все пункты."), L("Вернись сюда и нажми «Подключить „Здоровье“»."), L("Для пульса каждую минуту: в WHOOP открой Device Settings, включи HR Broadcast и добавь WHOOP здесь по Bluetooth.")],
               note: L("Через «Здоровье» WHOOP почти не отдаёт пульс за день и вариабельность. Их даёт Bluetooth. Фазы сна и температура приходят только через вход WHOOP."), match: ["whoop"]),
        Device(id: "garmin", name: "Garmin", icon: "applewatch.side.right",
               yes: [.pulse, .sleep, .steps, .kcal, .workouts], part: [.stages, .rest, .weight], ways: [.health, .bluetooth],
               steps: share("Garmin Connect", L("Ещё → Настройки → Подключённые приложения → Apple Health")) + [L("Для живого пульса включи на часах «Трансляцию пульса» и добавь их по Bluetooth.")],
               note: L("Вариабельность, дыхание, кислород и температуру Garmin на iPhone не передаёт. Чтобы данные обновились, открой Garmin Connect."), match: ["garmin", "connect"]),
        Device(id: "oura", name: "Oura", icon: "circle.circle",
               yes: [.pulse, .sleep, .stages, .resp, .steps, .kcal, .workouts], part: [.rest, .weight],
               steps: share("Oura", L("Меню → Settings → Apple Health")),
               note: L("Вариабельность, температуру и кислород Oura показывает только у себя: в «Здоровье» они не приходят."), match: ["oura"]),
        Device(id: "fitbit", name: "Fitbit, Google Pixel Watch", icon: "applewatch.watchface",
               yes: [.pulse, .sleep, .steps, .workouts], part: [.stages, .rest, .hrv, .resp, .spo2, .kcal],
               steps: share("Google Health", L("Настройки → Apple Health")),
               note: L("Приложение Fitbit теперь называется Google Health. Нужна свежая версия: старые в «Здоровье» не писали. Сами Pixel Watch настраиваются только с Android."), match: ["fitbit", "google health"]),
        Device(id: "samsung", name: "Samsung Galaxy Watch", icon: "applewatch.slash", yes: [], ways: [],
               steps: [], note: L("Galaxy Watch4 и новее с iPhone не соединяются: так решила Samsung. Обойти это нельзя. С iPhone работают Apple Watch, Garmin, WHOOP, Oura, Amazfit и другие из списка."), works: false),
        Device(id: "amazfit", name: "Amazfit, Zepp", icon: "applewatch.side.right",
               yes: [.pulse, .sleep, .steps, .kcal, .workouts], part: [.stages, .rest, .spo2, .hrv], ways: [.health, .bluetooth],
               steps: share("Zepp", L("Профиль → Добавить аккаунты → Apple Health")) + [L("Для живого пульса включи на часах трансляцию пульса и добавь их по Bluetooth.")],
               note: L("Вариабельность приходит только с некоторых моделей."), match: ["zepp", "amazfit", "huami"]),
        Device(id: "xiaomi", name: "Xiaomi, Redmi", icon: "applewatch.side.right",
               yes: [.steps, .workouts], part: [.pulse, .sleep, .stages, .rest, .spo2, .kcal, .weight], ways: [.health, .bluetooth],
               steps: share("Mi Fitness", L("Профиль → Подключённые приложения → Apple Health")) + [L("Если на браслете есть «Трансляция пульса», включи её и добавь его по Bluetooth.")],
               note: L("Что именно придёт, зависит от модели."), match: ["mi fitness", "xiaomi", "zepp life", "mi fit"]),
        Device(id: "huawei", name: "Huawei", icon: "applewatch.watchface",
               yes: [], part: [.pulse, .sleep, .steps, .kcal, .workouts, .weight], ways: [.health, .bluetooth],
               steps: share("Huawei Health", L("Я → Настройки → Обмен данными → «Здоровье»")) + [L("Для живого пульса включи на часах «Трансляцию пульса» и добавь их по Bluetooth.")],
               note: L("Отзывы расходятся: у части людей доходят только шаги и тренировки. Надёжнее всего пульс по Bluetooth."), match: ["huawei"]),
        Device(id: "honor", name: "Honor", icon: "applewatch.watchface",
               yes: [], part: [.pulse, .sleep, .steps, .kcal, .workouts], ways: [.health, .bluetooth],
               steps: share("Honor Health", L("Я → Настройки → Apple Health, если такой пункт есть")),
               note: L("Работает не у всех: на новых моделях данные часто остаются только в Honor Health."), match: ["honor"]),
        Device(id: "polar", name: "Polar", icon: "heart.circle",
               yes: [.sleep, .steps, .kcal, .workouts], part: [.pulse, .weight], ways: [.bluetooth, .health],
               steps: share("Polar Flow", L("Общие настройки → Apple Health")) + [L("Нагрудный датчик или часы в режиме датчика добавь по Bluetooth: пульс пойдёт сразу.")],
               note: L("В «Здоровье» приходит пульс только с тренировок."), match: ["polar"]),
        Device(id: "coros", name: "COROS", icon: "applewatch.side.right",
               yes: [.pulse, .sleep, .steps, .workouts], part: [.stages, .rest, .kcal], ways: [.health, .bluetooth],
               steps: share("COROS", L("Профиль → Настройки → 3rd Party Apps → Apple Health")),
               note: L("Вариабельность COROS не передаёт."), match: ["coros"]),
        Device(id: "suunto", name: "Suunto", icon: "applewatch.side.right",
               yes: [.workouts], part: [.pulse, .sleep, .steps, .kcal], ways: [.health, .bluetooth],
               steps: share("Suunto", L("Профиль → Сервисы → Apple Health")),
               note: L("Точно приходят тренировки. Остальное зависит от модели и версии приложения."), match: ["suunto"]),
        Device(id: "withings", name: "Withings", icon: "scalemass",
               yes: [.weight, .steps, .sleep, .workouts], part: [.pulse, .rest, .hrv, .resp, .spo2, .temp, .vo2],
               steps: share("Withings", L("Профиль → Приложения → Apple Health")),
               note: L("Весы передают вес, часы — ещё сон и шаги. Непрерывный пульс приходит не всегда."), match: ["withings", "health mate"]),
        Device(id: "ultrahuman", name: "Ultrahuman", icon: "circle.circle",
               yes: [.pulse, .sleep, .hrv, .steps], part: [.stages, .rest, .spo2, .temp, .kcal],
               steps: share("Ultrahuman", L("Профиль → Apple Health")), note: L("Набор зависит от версии приложения."), match: ["ultrahuman"]),
        Device(id: "ringconn", name: "RingConn", icon: "circle.circle",
               yes: [.pulse, .sleep, .steps], part: [.stages, .rest, .hrv, .spo2, .kcal],
               steps: share("RingConn", L("Настройки → Apple Health")), note: L("Про вариабельность отзывы расходятся: может не прийти."), match: ["ringconn"]),
        Device(id: "wahoo", name: "Wahoo", icon: "heart.circle",
               yes: [], part: [.pulse, .workouts, .kcal], ways: [.bluetooth, .health],
               steps: [L("Надень датчик: он включится сам."), L("Нажми «Добавить по Bluetooth» и выбери его в списке.")], match: ["wahoo"]),
        Device(id: "strap", name: L("Нагрудный датчик пульса"), icon: "heart.fill",
               yes: [], part: [.pulse, .hrv, .rest, .sleep], ways: [.bluetooth],
               steps: [L("Смочи контакты и надень датчик: он включится сам."), L("Нажми «Добавить по Bluetooth» и выбери датчик с сердечком.")],
               note: L("Самый точный пульс на тренировке. Данные есть только пока датчик надет и телефон рядом.")),
        Device(id: "scale", name: L("Умные весы"), icon: "scalemass.fill", yes: [.weight],
               steps: [L("В приложении весов включи запись в Apple Health."), L("Нажми «Подключить „Здоровье“»."), L("Новый вес появится здесь. В дневник он попадёт, когда ты подтвердишь.")]),
        Device(id: "other", name: L("Другое устройство"), icon: "questionmark.circle",
               yes: [], part: Datum.allCases, ways: [.health, .bluetooth],
               steps: [L("Поищи в приложении устройства слова Apple Health или «Здоровье» и включи передачу."), L("Нажми «Подключить „Здоровье“» здесь."), L("Если такого пункта нет, включи на устройстве трансляцию пульса и добавь его по Bluetooth.")],
               note: L("Если нет ни того ни другого, подключить устройство нельзя."))
    ] }
}

extension Store {
    var devices: [Device] { (db.profile.devices ?? []).compactMap(Device.by) }
}

extension HealthManager {
    /// When this kind of data last came from this device; `nil` — never.
    func last(_ kind: Datum, _ d: Device) -> Date? {
        let m = feed[kind.rawValue] ?? [:]
        let hit = d.match.isEmpty ? m : m.filter { k, _ in d.match.contains { k.lowercased().contains($0) } }
        return hit.values.max().map { Date(timeIntervalSince1970: $0) }
    }
    static func ago(_ d: Date) -> String {
        let m = max(0, Int(Date().timeIntervalSince(d) / 60))
        if m < 2 { return L("только что") }
        if m < 60 { return LF("{0} мин назад", "\(m)") }
        if m < 60 * 24 { return LF("{0} ч назад", "\(m / 60)") }
        return LF("{0} дн. назад", "\(m / 1440)")
    }
}

// MARK: - Choosing

/// «Что ты носишь?» — onboarding and profile.
struct DevicePicker: View {
    @Binding var picked: [String]?
    private func toggle(_ id: String) {
        haptic()
        var p = picked ?? []
        if let i = p.firstIndex(of: id) { p.remove(at: i) } else { p.append(id) }
        withAnimation(Motion.snappy) { picked = p.isEmpty ? nil : p }
    }
    var body: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Device.all) { d in
                    let on = picked?.contains(d.id) == true
                    Button { toggle(d.id) } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Image(systemName: d.icon).font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(on ? Theme.accent : Theme.text2)
                                Spacer()
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 20))
                                    .foregroundStyle(on ? Theme.accent : Theme.text3.opacity(0.5))
                            }
                            Text(d.name).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text)
                                .lineLimit(2).multilineTextAlignment(.leading).minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity, minHeight: 36, alignment: .topLeading)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(on ? Theme.accentSoft : Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(on ? Theme.accent : Theme.stroke, lineWidth: on ? 1.5 : 1))
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Button { haptic(); withAnimation(Motion.snappy) { picked = [] } } label: {
                HStack {
                    Text(L("Ничего нет")).font(F.headline).foregroundStyle(Theme.text)
                    Spacer()
                    Image(systemName: picked == [] ? "checkmark.circle.fill" : "circle").font(.system(size: 20)).foregroundStyle(picked == [] ? Theme.accent : Theme.text3.opacity(0.5))
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(picked == [] ? Theme.accentSoft : Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(picked == [] ? Theme.accent : Theme.stroke))
            }
            .buttonStyle(PressStyle())
        }
    }
}

struct DevicePickerSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [String]? = nil
    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.m) {
                    Text(L("Что ты носишь?")).font(F.title).foregroundStyle(Theme.text)
                    Text(L("Можно выбрать несколько. Покажу, что даёт каждое, и помогу подключить.")).font(F.sub).foregroundStyle(Theme.text2)
                    DevicePicker(picked: $picked)
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: L("Готово"), icon: "checkmark", enabled: picked != nil) { store.db.profile.devices = picked ?? []; dismiss() }
                    .padding(.horizontal, S.page).padding(.vertical, 10).background(.ultraThinMaterial)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
            .onAppear { picked = store.db.profile.devices }
        }
    }
}

// MARK: - My devices

struct PulseSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var health = HealthManager.shared
    @ObservedObject var pulse = PulseManager.shared
    @State private var pick = false
    @State private var open: Device? = nil
    @State private var ble = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.m) {
                    if store.devices.isEmpty { empty } else {
                        ForEach(store.devices) { d in
                            Button { haptic(); open = d } label: { row(d) }.buttonStyle(PressStyle())
                        }
                        SecondaryButton(title: L("Добавить или убрать устройства"), icon: "plus") { pick = true }
                    }
                    HealthConnectCard()
                    if pulse.savedID != nil || store.devices.isEmpty { bluetooth }
                    if let w = health.scale { scaleCard(w) }
                    Text(L("Если устройств несколько, Flante берёт каждую минуту и каждый шаг один раз."))
                        .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .navigationTitle(L("Мои устройства"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
            .sheet(isPresented: $pick) { DevicePickerSheet().environmentObject(store) }
            .sheet(item: $open) { DeviceSheet(device: $0).environmentObject(store) }
            .sheet(isPresented: $ble) { BluetoothSheet().environmentObject(store) }
            .onAppear { health.syncIfEnabled(store: store) }
        }
        .presentationDragIndicator(.visible)
    }

    private var empty: some View {
        Card(padding: S.l) {
            VStack(spacing: S.m) {
                Image(systemName: "applewatch.radiowaves.left.and.right").font(.system(size: 40, weight: .semibold)).foregroundStyle(Theme.accent)
                Text(L("Что ты носишь?")).font(F.title).foregroundStyle(Theme.text)
                Text(L("Выбери часы, кольцо или браслет. Покажу, какие данные он отдаёт, и проведу по шагам.")).font(F.sub).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
                PrimaryButton(title: L("Выбрать"), icon: "plus") { haptic(.medium); pick = true }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func state(_ d: Device) -> (String, Color) {
        if !d.works { return (L("Не работает с iPhone"), Theme.bad) }
        if d.ways.contains(.bluetooth), pulse.status == .connected, pulse.bpm > 0 { return (LF("Пульс сейчас: {0}", "\(pulse.bpm)"), Theme.good) }
        if let t = Datum.allCases.compactMap({ health.last($0, d) }).max() { return (LF("Данные: {0}", HealthManager.ago(t)), Date().timeIntervalSince(t) < 86400 * 2 ? Theme.good : Theme.fat) }
        return (health.enabled ? L("Данных пока нет. Нажми, помогу") : L("Не подключено"), Theme.fat)
    }

    private func row(_ d: Device) -> some View {
        let s = state(d)
        return Card {
            HStack(spacing: 14) {
                Image(systemName: d.works ? d.icon : "applewatch.slash").font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.accent)
                    .frame(width: 46, height: 46).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accentSoft))
                VStack(alignment: .leading, spacing: 4) {
                    Text(d.name).font(F.headline).foregroundStyle(Theme.text)
                    HStack(spacing: 6) { Circle().fill(s.1).frame(width: 7, height: 7); Text(s.0).font(F.sub).foregroundStyle(Theme.text2).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
            }
        }
    }

    private var bluetooth: some View {
        Button { haptic(); ble = true } label: {
            Card {
                HStack(spacing: 14) {
                    Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.accent).frame(width: 46, height: 46)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accentSoft))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("Пульс по Bluetooth")).font(F.headline).foregroundStyle(Theme.text)
                        Text(pulse.savedID == nil ? L("Для устройств с трансляцией пульса") : (pulse.deviceName.isEmpty ? L("Устройство добавлено") : pulse.deviceName)).font(F.sub).foregroundStyle(Theme.text2)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                }
            }
        }
        .buttonStyle(PressStyle())
    }

    @ViewBuilder private func scaleCard(_ w: (kg: Double, date: Date, src: String)) -> some View {
        if !store.db.weights.contains(where: { $0.date.isSameDay(w.date) }) {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Label(LF("Новый вес: {0}", Units.weight(w.kg)), systemImage: "scalemass.fill").font(F.headline).foregroundStyle(Theme.text)
                    Text("\(w.src) · \(DF.dayTitle(w.date))").font(F.sub).foregroundStyle(Theme.text2)
                    SecondaryButton(title: L("Записать в дневник"), icon: "plus") { store.addWeight(w.kg, date: w.date) }
                }
            }
        }
    }
}

struct HealthConnectCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var health = HealthManager.shared
    private var line: (String, Color) {
        switch health.status {
        case .asking: return (L("Жду разрешения…"), Theme.text2)
        case .syncing: return (L("Загружаю данные…"), Theme.text2)
        case .failed(let t): return (t, Theme.bad)
        case .noData: return (L("Доступ есть, но данных нет. Открой «Здоровье» → фото профиля → Приложения → Flante и включи всё."), Theme.fat)
        default: return (health.enabled ? (health.sources.isEmpty ? L("Подключено") : L("Данные от: ") + health.sources.prefix(4).joined(separator: ", ")) : L("Через него данные отдают почти все часы и кольца."), Theme.text2)
        }
    }
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: S.m) {
                HStack(spacing: 14) {
                    Image(systemName: "heart.text.square.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.accent).frame(width: 46, height: 46)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accentSoft))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("Приложение «Здоровье»")).font(F.headline).foregroundStyle(Theme.text)
                        Text(line.0).font(F.sub).foregroundStyle(line.1).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                if health.enabled {
                    HStack(spacing: 10) {
                        SecondaryButton(title: health.status == .syncing ? L("Обновляю…") : L("Обновить")) { haptic(); health.syncIfEnabled(store: store) }
                        Button(role: .destructive) { haptic(); health.disconnect() } label: { Text(L("Отключить")).font(F.sub.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44) }
                    }
                } else {
                    PrimaryButton(title: health.status == .asking ? L("Жду…") : L("Подключить «Здоровье»"), icon: "heart.text.square", enabled: health.status != .asking) { haptic(.medium); health.connect(store: store) }
                }
            }
        }
    }
}

/// One device: what comes, how to connect, is it coming right now.
struct DeviceSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var health = HealthManager.shared
    @ObservedObject var pulse = PulseManager.shared
    let device: Device
    @State private var ble = false
    @State private var whoop = false

    private var live: Bool { device.ways.contains(.bluetooth) && pulse.status == .connected && pulse.bpm > 0 }
    private var anyData: Bool { live || Datum.allCases.contains { health.last($0, device) != nil } }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.m) {
                    HStack(spacing: 16) {
                        Image(systemName: device.works ? device.icon : "applewatch.slash").font(.system(size: 28, weight: .semibold)).foregroundStyle(Theme.accent)
                            .frame(width: 68, height: 68).background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.accentSoft))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(device.name).font(F.title).foregroundStyle(Theme.text)
                            Text(!device.works ? L("Не работает с iPhone") : (anyData ? L("Данные идут") : L("Ещё не подключено"))).font(F.sub).foregroundStyle(!device.works ? Theme.bad : (anyData ? Theme.good : Theme.text2))
                        }
                        Spacer(minLength: 0)
                    }
                    if let n = device.note { NoteLine(icon: device.works ? "info.circle.fill" : "exclamationmark.triangle.fill", text: n, color: device.works ? Theme.accent : Theme.bad) }
                    if device.works {
                        if !anyData { steps; buttons }
                        data
                        if anyData { steps; buttons }
                        Text(L("Проверено в декабре 2026. Набор зависит от модели, страны и версии приложения. «Здоровье» не сообщает нам, какие разрешения выключены, поэтому проверяем по тому, что пришло."))
                            .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
            .sheet(isPresented: $ble) { BluetoothSheet().environmentObject(store) }
            .sheet(isPresented: $whoop) { WhoopSheet().environmentObject(store) }
        }
    }

    private var steps: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Как подключить")).font(F.headline).foregroundStyle(Theme.text)
                ForEach(Array(device.steps.enumerated()), id: \.offset) { i, t in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)").font(F.number(13)).foregroundStyle(Theme.onAccent).frame(width: 24, height: 24).background(Circle().fill(Theme.accent))
                        Text(t).font(F.sub).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        if device.ways.contains(.health) {
            if health.enabled { SecondaryButton(title: L("Проверить ещё раз"), icon: "arrow.clockwise") { haptic(); health.syncIfEnabled(store: store) } }
            else { PrimaryButton(title: L("Подключить «Здоровье»"), icon: "heart.text.square") { haptic(.medium); health.connect(store: store) } }
        }
        if case .failed(let t) = health.status { Text(t).font(F.sub).foregroundStyle(Theme.bad) }
        if device.ways.contains(.bluetooth) { SecondaryButton(title: pulse.savedID == nil ? L("Добавить по Bluetooth") : L("Пульс по Bluetooth"), icon: "dot.radiowaves.left.and.right") { haptic(); ble = true } }
        if device.ways.contains(.whoop) { SecondaryButton(title: L("Войти через WHOOP"), icon: "person.crop.circle") { haptic(); whoop = true } }
    }

    private func line(_ k: Datum) -> (String, Color, String) {
        if k == .pulse, live { return (LF("сейчас {0}", "\(pulse.bpm)"), Theme.good, "checkmark.circle.fill") }
        if let t = health.last(k, device) { return (HealthManager.ago(t), Theme.good, "checkmark.circle.fill") }
        switch device.level(k) {
        case .yes: return (health.enabled ? L("не приходит: включи в приложении") : L("придёт"), health.enabled ? Theme.fat : Theme.text2, health.enabled ? "exclamationmark.circle.fill" : "circle")
        case .part: return (L("зависит от модели"), Theme.text3, "circle.lefthalf.filled")
        case .no: return (L("не передаёт"), Theme.text3, "minus.circle")
        }
    }

    private var data: some View {
        VStack(alignment: .leading, spacing: S.s) {
            SectionLabel(title: L("Что приходит"))
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(Datum.allCases.enumerated()), id: \.element) { i, k in
                        let l = line(k)
                        if i > 0 { RowDivider(inset: 50) }
                        HStack(spacing: 12) {
                            Image(systemName: k.icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text2).frame(width: 22)
                            Text(k.title).font(F.sub.weight(.medium)).foregroundStyle(Theme.text)
                            Spacer(minLength: 8)
                            Text(l.0).font(F.caption).foregroundStyle(l.1).multilineTextAlignment(.trailing)
                            Image(systemName: l.2).font(.system(size: 14)).foregroundStyle(l.1)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    }
                }
            }
        }
    }
}

struct NoteLine: View {
    var icon: String
    var text: String
    var color: Color
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.system(size: 14)).foregroundStyle(color).padding(.top, 1)
            Text(text).font(F.sub).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(color.opacity(0.12)))
    }
}
