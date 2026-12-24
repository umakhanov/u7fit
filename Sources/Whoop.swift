import SwiftUI
import AuthenticationServices

// WHOOP through the official API. Sign-in happens on WHOOP's own page; the access is kept on our server (encrypted),
// this phone only receives ready numbers of the signed-in Flante account. The website shows the same (whoop.js).

struct WhoopSleep: Codable, Equatable {
    var start: Double
    var end: Double
    var asleep: Double?
    var light: Double?
    var deep: Double?
    var rem: Double?
    var awake: Double?
    var perf: Double?
    var cons: Double?
    var eff: Double?
    var resp: Double?
    var need: Double?
}

struct WhoopDay: Codable, Equatable {
    var recovery: Double?
    var hrv: Double?
    var rhr: Double?
    var spo2: Double?
    var temp: Double?
    var calibrating: Bool?
    var recState: String?
    var strain: Double?
    var kcal: Double?
    var avg: Double?
    var max: Double?
    var steps: Double?
    var open: Bool?
    var sleep: WhoopSleep?
}

struct WhoopWorkout: Codable, Equatable, Identifiable {
    var id: String
    var start: Double
    var min: Double
    var sport: String
    var strain: Double?
    var avg: Double?
    var max: Double?
    var kcal: Double?
    var km: Double?
    var zones: [Double]?
    var date: Date { Date(timeIntervalSince1970: start) }

    /// In the words the rest of the app uses for watch activities.
    var kind: String {
        switch sport.lowercased().replacingOccurrences(of: "_", with: "-") {
        case "weightlifting", "weightlifting-msk", "powerlifting": return L("Силовая")
        case "functional-fitness": return L("Кросс-тренинг")
        case "hiit": return L("Интервальная")
        case "running": return L("Бег")
        case "walking": return L("Ходьба")
        case "hiking", "hiking/rucking": return L("Поход")
        case "cycling", "spin": return L("Велосипед")
        case "swimming": return L("Плавание")
        case "yoga", "hot yoga": return L("Йога")
        case "stretching": return L("Растяжка")
        case "boxing", "kickboxing", "martial arts", "jiu jitsu", "wrestling": return L("Единоборства")
        case "rowing": return L("Гребля")
        case "elliptical": return L("Эллипс")
        case "stairmaster": return L("Лестница")
        case "jumping rope": return L("Скакалка")
        case "dance": return L("Танцы")
        case "activity": return L("Активность")
        default: return sport.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ").capitalized
        }
    }
}

struct WhoopState: Codable, Equatable {
    var ready: Bool = true
    var connected: Bool = false
    var name: String?
    var synced: Double?
    var error: String?
    var days: [String: WhoopDay]?
    var workouts: [WhoopWorkout]?
}

/// The last numbers, readable from plain calculations (calories of the day). Whose they are is always checked.
enum WhoopData {
    static var login = ""
    static var state = WhoopState()
    static func workouts(on d: Date, login l: String) -> [WhoopWorkout] {
        login == l && state.connected ? (state.workouts ?? []).filter { $0.date.isSameDay(d) } : []
    }
}

@MainActor
final class WhoopStore: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = WhoopStore()
    @Published private(set) var state = WhoopState() { didSet { WhoopData.login = login; WhoopData.state = state } }
    @Published var busy = false
    @Published var message: String? = nil
    private(set) var login = ""
    private var session: ASWebAuthenticationSession?
    private var lastLoad = Date.distantPast

    private func cacheKey(_ l: String) -> String { "flante.whoop.\(l)" }
    var connected: Bool { state.connected }

    /// Another account on this phone must never see the previous person's numbers.
    private func use(_ store: Store) {
        guard login != store.login else { return }
        login = store.login
        state = WhoopState()
        lastLoad = .distantPast
        if let d = UserDefaults.standard.data(forKey: cacheKey(login)), let s = try? JSONDecoder().decode(WhoopState.self, from: d) { state = s }
    }

    private func apply(_ json: [String: Any], _ store: Store, for owner: String) {
        guard owner == store.login, let d = try? JSONSerialization.data(withJSONObject: json), let s = try? JSONDecoder().decode(WhoopState.self, from: d) else { return }
        store.objectWillChange.send()
        withAnimation(Motion.smooth) { state = s }
        if s.connected { UserDefaults.standard.set(d, forKey: cacheKey(owner)) } else { UserDefaults.standard.removeObject(forKey: cacheKey(owner)) }
    }

    func signedOut() {
        UserDefaults.standard.removeObject(forKey: cacheKey(login))
        login = ""
        state = WhoopState()
    }

    func load(_ store: Store, force: Bool = false) async {
        guard store.token != nil else { return }
        use(store)
        if !force && Date().timeIntervalSince(lastLoad) < 300 { return }
        guard !busy else { return }
        lastLoad = Date()
        busy = force
        defer { busy = false }
        let owner = store.login
        do {
            let j = force ? try await store.request("whoop/sync", method: "POST", body: Data("{}".utf8), timeout: 60) : try await store.request("whoop", timeout: 60)
            apply(j, store, for: owner)
        } catch {
            if force { message = error.localizedDescription }
        }
    }

    func connect(_ store: Store) async {
        use(store)
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let owner = store.login
        do {
            let j = try await store.request("whoop/start", method: "POST", body: Data(#"{"app":true}"#.utf8))
            guard let s = j["url"] as? String, let url = URL(string: s) else { throw APIError(message: L("WHOOP не отвечает")) }
            let back: URL = try await withCheckedThrowingContinuation { c in
                var done = false     // the continuation may be resumed only once
                let a = ASWebAuthenticationSession(url: url, callbackURLScheme: "flante") { u, e in
                    guard !done else { return }
                    done = true
                    if let u { c.resume(returning: u) } else { c.resume(throwing: e ?? APIError(message: L("Вход через WHOOP отменён"))) }
                }
                a.presentationContextProvider = self
                session = a
                if !a.start(), !done { done = true; c.resume(throwing: APIError(message: L("Не получилось открыть вход WHOOP"))) }
            }
            session = nil
            let q = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard let code = q.first(where: { $0.name == "code" })?.value, let st = q.first(where: { $0.name == "state" })?.value else {
                message = L("Вход через WHOOP отменён"); return
            }
            let body = try JSONSerialization.data(withJSONObject: ["code": code, "state": st])
            apply(try await store.request("whoop/finish", method: "POST", body: body, timeout: 90), store, for: owner)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            session = nil
            let cancelled = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
            message = cancelled ? nil : error.localizedDescription
        }
    }

    func disconnect(_ store: Store) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let owner = store.login
        do { apply(try await store.request("whoop/off", method: "POST", body: Data("{}".utf8), timeout: 40), store, for: owner) } catch { message = error.localizedDescription }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first { $0.isKeyWindow } }.first ?? ASPresentationAnchor()
        }
    }

    // MARK: Numbers

    func day(_ d: Date) -> WhoopDay? { state.connected ? state.days?[Store.hrDayKey(d)] : nil }
    func workouts(on d: Date) -> [WhoopWorkout] { WhoopData.workouts(on: d, login: login) }

    /// Why there is nothing new, in plain words.
    var problem: (title: String, text: String)? {
        switch state.error ?? "" {
        case "again": return (L("Доступ закончился"), L("Подключи WHOOP ещё раз: старое разрешение больше не действует."))
        case "denied": return (L("WHOOP закрыл доступ к данным"), L("Обычно это значит, что подписка закончилась. Прошлые цифры сохранены."))
        case "later": return (L("WHOOP сейчас не отвечает"), L("Показываю то, что получил раньше. Попробую ещё раз сам."))
        default: break
        }
        guard let last = state.days?.keys.max() else {
            return (L("Данных пока нет"), L("WHOOP ещё ничего не прислал. Открой приложение WHOOP, чтобы браслет синхронизировался."))
        }
        if last < Store.hrDayKey(Date().adding(days: -2)) {
            return (L("Новых данных нет"), LF("Последние — {0}. Проверь, что браслет надет, синхронизирован и подписка WHOOP активна.", last))
        }
        return nil
    }
}

extension Store {
    /// WHOOP workouts as watch activities. WHOOP gives the full burn, we count only what is above rest.
    func whoopActs(on day: Date) -> [HealthAct] {
        WhoopData.workouts(on: day, login: login).map { w in
            HealthAct(start: w.date, min: w.min, kcal: w.kcal.map { max(0, ($0 - bmr / 1440 * w.min).rounded()) }, avgHR: w.avg, kind: w.kind, src: "WHOOP")
        }
    }

    /// The WHOOP record of one of our workouts.
    func whoopMatch(_ w: Workout) -> WhoopWorkout? {
        let list = WhoopData.workouts(on: w.date, login: login), acts = whoopActs(on: w.date)
        guard !list.isEmpty else { return nil }
        var used = Set<Int>()
        for x in workouts(on: w.date) {
            if let i = matchedAct(x, in: acts, used: used) {
                if x.id == w.id { return list[i] }
                used.insert(i)
            }
        }
        return nil
    }
}

// MARK: - Views

enum WhoopUI {
    static func color(_ r: Double) -> Color { r >= 67 ? Theme.good : (r >= 34 ? Theme.fat : Theme.bad) }
    static func word(_ r: Double) -> String { r >= 67 ? L("высокое") : (r >= 34 ? L("среднее") : L("низкое")) }
    static func hm(_ m: Double) -> String { LF("{0} ч {1}", "\(Int(m.rounded()) / 60)", String(format: "%02d", Int(m.rounded()) % 60)) }
    static func num(_ v: Double?, _ d: Int = 0) -> String { v.map { fmt($0, d) } ?? "—" }
    static func time(_ t: Double) -> String { DF.string(Date(timeIntervalSince1970: t), "HH:mm") }
}

struct WhoopTag: View {
    var body: some View {
        Text("WHOOP").font(.system(size: 10.5, weight: .heavy)).tracking(0.8).foregroundStyle(Theme.text2)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.card2))
    }
}

struct WhoopRing: View {
    var value: Double?
    var size: CGFloat
    var body: some View {
        ZStack {
            RingView(progress: (value ?? 0) / 100, colors: [value.map { WhoopUI.color($0) } ?? Theme.text3], lineWidth: size * 0.095)
            VStack(spacing: 0) {
                Text(value.map { "\(Int($0))%" } ?? "—").font(F.number(size * 0.27)).foregroundStyle(Theme.text)
                Text(value.map { WhoopUI.word($0) } ?? L("считает")).font(F.caption).foregroundStyle(Theme.text3)
            }
        }
        .frame(width: size, height: size)
    }
}

/// The day's WHOOP numbers on the «Тело» tab.
struct WhoopCard: View {
    @ObservedObject var whoop = WhoopStore.shared
    var day: Date
    var onOpen: () -> Void

    var body: some View {
        if whoop.connected {
            let d = whoop.day(day), p = Calendar.current.isDateInToday(day) ? whoop.problem : nil
            Button { haptic(); onOpen() } label: {
                Card {
                    VStack(alignment: .leading, spacing: S.m) {
                        HStack {
                            Text(L("Восстановление")).font(F.headline).foregroundStyle(Theme.text)
                            Spacer()
                            WhoopTag()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                        }
                        if let d {
                            HStack(spacing: 18) {
                                WhoopRing(value: d.recovery, size: 108)
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack(spacing: 10) {
                                        mini("HRV", WhoopUI.num(d.hrv), L("мс"))
                                        mini(L("Пульс покоя"), WhoopUI.num(d.rhr), "")
                                    }
                                    HStack(spacing: 10) {
                                        mini(L("Сон"), d.sleep?.asleep.map { WhoopUI.hm($0) } ?? "—", "")
                                        mini(L("Нагрузка"), WhoopUI.num(d.strain, 1), "/ 21")
                                    }
                                }
                            }
                        }
                        if let p {
                            Text(p.title + ". " + p.text).font(F.sub).foregroundStyle(Theme.text2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        } else if d == nil {
                            Text(L("За этот день WHOOP ничего не прислал.")).font(F.sub).foregroundStyle(Theme.text2)
                        }
                    }
                }
            }
            .buttonStyle(PressStyle())
        }
    }

    private func mini(_ t: String, _ v: String, _ u: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(t).font(F.caption).foregroundStyle(Theme.text3).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(v).font(F.number(20)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                if !u.isEmpty { Text(u).font(F.caption).foregroundStyle(Theme.text3) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// «Подключить WHOOP» / «Подключён» row for the profile and settings.
struct WhoopRow: View {
    @ObservedObject var whoop = WhoopStore.shared
    var onOpen: () -> Void
    var body: some View {
        Button { haptic(); onOpen() } label: {
            HStack(spacing: 14) {
                Image(systemName: "heart.text.square.fill").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(whoop.connected ? Theme.onAccent : Theme.accent)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(whoop.connected ? Theme.accent : Theme.accentSoft))
                VStack(alignment: .leading, spacing: 2) {
                    Text("WHOOP").font(F.headline).foregroundStyle(Theme.text)
                    Text(whoop.connected ? LF("Подключён {0}", whoop.state.name ?? "") : (whoop.state.ready ? L("Восстановление, HRV, сон и нагрузка") : L("Вход ещё не настроен")))
                        .font(F.sub).foregroundStyle(Theme.text2).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct WhoopSheet: View {
    @EnvironmentObject var store: Store
    @ObservedObject var whoop = WhoopStore.shared
    @Environment(\.dismiss) private var dismiss
    @State var day = Date()
    @State private var confirmOff = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.m) {
                    if whoop.connected { numbers } else { intro }
                }
                .padding(S.page)
            }
            .refreshable { await whoop.load(store, force: true) }
            .background(AppBackground())
            .safeAreaInset(edge: .bottom) {
                if !whoop.connected {
                    PrimaryButton(title: whoop.busy ? L("Подключаю…") : L("Войти через WHOOP"), enabled: whoop.state.ready && !whoop.busy) { Task { await whoop.connect(store) } }
                        .padding(.horizontal, S.page).padding(.vertical, S.s).background(Theme.bg)
                }
            }
            .navigationTitle("WHOOP")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
            .alert("WHOOP", isPresented: Binding(get: { whoop.message != nil }, set: { if !$0 { whoop.message = nil } })) {
                Button(L("Понятно"), role: .cancel) {}
            } message: { Text(whoop.message ?? "") }
            .confirmationDialog(L("Отключить WHOOP? Доступ и сохранённые цифры WHOOP удалятся. Тренировки и еда останутся."), isPresented: $confirmOff, titleVisibility: .visible) {
                Button(L("Отключить"), role: .destructive) { Task { await whoop.disconnect(store) } }
            }
            .task { await whoop.load(store) }
        }
        .presentationDetents([.large])
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    // MARK: Before sign-in

    @ViewBuilder private var intro: some View {
        Card(padding: S.l) {
            VStack(spacing: 14) {
                IconBadge(system: "heart.text.square.fill", color: Theme.accent, size: 64)
                Text(L("Данные с браслета WHOOP")).font(F.title).foregroundStyle(Theme.text)
                Text(L("Восстановление, HRV, пульс покоя, стадии сна, нагрузка и тренировки. Видишь их только ты, в своём аккаунте."))
                    .font(F.sub).foregroundStyle(Theme.text2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        point(L("Вход на сайте WHOOP"), L("Пароль вводишь у них. Flante его не видит."))
        point(L("Доступ хранится на сервере"), L("В зашифрованном виде, отдельно для каждого."))
        point(L("Отключить можно в любой момент"), L("Доступ и сохранённые цифры сразу удалятся."))
        Text(L("Нужны аккаунт WHOOP и действующая подписка: без неё браслет не отдаёт новые данные.")).font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
        if !whoop.state.ready { note(L("Вход пока не настроен: владелец приложения ещё не добавил ключи WHOOP на сервер.")) }
    }

    private func point(_ t: String, _ s: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(Theme.accent).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(F.body.weight(.semibold)).foregroundStyle(Theme.text)
                Text(s).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func note(_ t: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 13)).foregroundStyle(Theme.fat).padding(.top, 1)
            Text(t).font(F.caption).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.fat.opacity(0.12)))
    }

    // MARK: Numbers

    @ViewBuilder private var numbers: some View {
        DateNavigator(date: $day)
        if Calendar.current.isDateInToday(day), let p = whoop.problem {
            note(p.title + ". " + p.text)
            if whoop.state.error == "again" { SecondaryButton(title: L("Подключить ещё раз")) { Task { await whoop.connect(store) } } }
        }
        if let d = whoop.day(day) {
            recovery(d)
            sleep(d.sleep)
            strain(d)
        } else {
            Card { Text(L("За этот день WHOOP ничего не прислал.")).font(F.sub).foregroundStyle(Theme.text2) }
        }
        let list = whoop.workouts(on: day)
        if !list.isEmpty { workouts(list) }
        SectionLabel(title: L("14 дней"))
        WhoopTrend(title: L("Восстановление"), unit: "%", color: Theme.good) { $0.recovery }
        WhoopTrend(title: "HRV", unit: " " + L("мс"), color: Theme.accent) { $0.hrv }
        WhoopTrend(title: L("Сон"), unit: "", color: Theme.water, hours: true) { $0.sleep?.asleep }
        WhoopTrend(title: L("Нагрузка"), unit: "", color: Theme.protein, digits: 1) { $0.strain }
        Text(L("Источник: WHOOP, официальный API. Калории силовых в «Сожжено» — оценка Flante по подходам; тренировка WHOOP в то же время второй раз не считается.")
             + (whoop.state.synced.map { " " + LF("Обновлено {0}.", WhoopUI.time($0)) } ?? ""))
            .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
        SecondaryButton(title: whoop.busy ? L("Обновляю…") : L("Обновить"), icon: "arrow.clockwise") { Task { await whoop.load(store, force: true) } }
        Button(role: .destructive) { confirmOff = true } label: {
            Text(L("Отключить WHOOP")).font(F.headline).foregroundStyle(Theme.bad).frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.plain)
    }

    private func line(_ t: String, _ v: String) -> some View {
        HStack {
            Text(t).font(F.sub).foregroundStyle(Theme.text2)
            Spacer()
            Text(v).font(F.number(16)).foregroundStyle(Theme.text)
        }
        .padding(.vertical, 5)
    }

    private func recovery(_ d: WhoopDay) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 20) {
                    WhoopRing(value: d.recovery, size: 128)
                    VStack(spacing: 0) {
                        line("HRV", d.hrv.map { fmt($0, 1) + " " + L("мс") } ?? "—")
                        line(L("Пульс покоя"), WhoopUI.num(d.rhr))
                        line(L("Кислород"), d.spo2.map { fmt($0, 1) + "%" } ?? "—")
                        if let t = d.temp { line(L("Температура кожи"), fmt(t, 1) + "°") }
                    }
                }
                if d.recovery == nil {
                    Text(d.recState == "UNSCORABLE" ? L("WHOOP не смог посчитать эту ночь: браслет снимали или было мало данных.") : L("WHOOP ещё считает восстановление."))
                        .font(F.caption).foregroundStyle(Theme.text3)
                } else if d.calibrating == true {
                    Text(L("WHOOP ещё привыкает к тебе, первые дни оценка неточная.")).font(F.caption).foregroundStyle(Theme.text3)
                }
            }
        }
    }

    private struct Stage: Identifiable { var id: String { name }; let name: String; let min: Double; let color: Color }

    private func sleep(_ s: WhoopSleep?) -> some View {
        let st: [Stage] = [Stage(name: L("Глубокий"), min: s?.deep ?? 0, color: Theme.protein), Stage(name: L("Быстрый (REM)"), min: s?.rem ?? 0, color: Theme.carbs),
                           Stage(name: L("Лёгкий"), min: s?.light ?? 0, color: Theme.water), Stage(name: L("Бодрствование"), min: s?.awake ?? 0, color: Theme.text3)]
        let sum = max(1, st.reduce(0) { $0 + $1.min })
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("Сон")).font(F.headline).foregroundStyle(Theme.text)
                    Spacer()
                    if let s { Text(WhoopUI.time(s.start) + " – " + WhoopUI.time(s.end)).font(F.caption).foregroundStyle(Theme.text3) }
                }
                if let s, let asleep = s.asleep {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(WhoopUI.hm(asleep)).font(F.number(32)).foregroundStyle(Theme.text)
                        if let n = s.need { Text(LF("из {0} нужных", WhoopUI.hm(n))).font(F.sub).foregroundStyle(Theme.text2) }
                    }
                    GeometryReader { g in
                        HStack(spacing: 3) {
                            ForEach(st) { x in RoundedRectangle(cornerRadius: 4).fill(x.color).frame(width: max(3, (g.size.width - 9) * CGFloat(x.min / sum))) }
                        }
                    }
                    .frame(height: 12)
                    ForEach(st) { x in
                        HStack(spacing: 8) {
                            Circle().fill(x.color).frame(width: 7, height: 7)
                            Text(x.name).font(F.sub).foregroundStyle(Theme.text2)
                            Spacer()
                            Text(WhoopUI.hm(x.min)).font(F.number(15)).foregroundStyle(Theme.text)
                            Text("\(Int((x.min / sum * 100).rounded()))%").font(F.caption).foregroundStyle(Theme.text3).frame(width: 38, alignment: .trailing)
                        }
                    }
                    RowDivider(inset: 0)
                    line(L("Качество сна"), s.perf.map { fmt($0) + "%" } ?? "—")
                    line(L("Эффективность"), s.eff.map { fmt($0) + "%" } ?? "—")
                    line(L("Регулярность"), s.cons.map { fmt($0) + "%" } ?? "—")
                    line(L("Дыхание"), s.resp.map { fmt($0, 1) + " " + L("вд/мин") } ?? "—")
                } else {
                    Text(L("Сон не записан или ещё считается.")).font(F.sub).foregroundStyle(Theme.text2)
                }
            }
        }
    }

    private func strain(_ d: WhoopDay) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(L("Нагрузка за день")).font(F.headline).foregroundStyle(Theme.text)
                    Spacer()
                    Text(WhoopUI.num(d.strain, 1)).font(F.number(26)).foregroundStyle(Theme.protein)
                    Text("/ 21").font(F.caption).foregroundStyle(Theme.text3)
                }
                .padding(.bottom, 4)
                if let k = d.kcal, k > 0 { line(L("Всего потрачено за день"), LF("{0} ккал", fmt(k))) }
                if let a = d.avg { line(L("Средний пульс"), fmt(a)) }
                if let m = d.max { line(L("Максимальный пульс"), fmt(m)) }
                if let s = d.steps { line(L("Шаги"), fmt(s)) }
                if d.open == true { Text(L("День ещё идёт, цифры растут.")).font(F.caption).foregroundStyle(Theme.text3) }
            }
        }
    }

    private func workouts(_ list: [WhoopWorkout]) -> some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach(list) { w in
                    if w.id != list.first?.id { RowDivider(inset: 16) }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(w.kind).font(F.headline).foregroundStyle(Theme.text)
                            Spacer()
                            Text(WhoopUI.num(w.strain, 1)).font(F.number(18)).foregroundStyle(Theme.protein)
                        }
                        Text(WhoopWorkoutLine.details(w)).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                        if let z = w.zones, z.reduce(0, +) > 0 { zoneBar(z) }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func zoneBar(_ z: [Double]) -> some View {
        let colors = [Theme.text3, Theme.water, Theme.carbs, Theme.fat, Theme.kcal, Theme.bad], sum = max(1, z.reduce(0, +))
        return GeometryReader { g in
            HStack(spacing: 3) {
                ForEach(Array(z.prefix(6).enumerated()), id: \.offset) { i, m in
                    if m > 0 { RoundedRectangle(cornerRadius: 3).fill(colors[i]).frame(width: max(3, (g.size.width - 15) * CGFloat(m / sum))) }
                }
            }
        }
        .frame(height: 8)
    }
}

struct WhoopTrend: View {
    @ObservedObject var whoop = WhoopStore.shared
    var title: String
    var unit: String
    var color: Color
    var digits = 0
    var hours = false
    var value: (WhoopDay) -> Double?

    var body: some View {
        let days = whoop.state.days ?? [:]
        let v = days.keys.sorted().suffix(14).compactMap { k in days[k].flatMap(value) }
        if v.count > 1, let lo = v.min(), let hi = v.max() {
            let avg = v.reduce(0, +) / Double(v.count)
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(title).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text)
                        Spacer()
                        Text(LF("среднее {0}", hours ? WhoopUI.hm(avg) : fmt(avg, digits) + unit)).font(F.caption).foregroundStyle(Theme.text3)
                    }
                    GeometryReader { g in
                        let p = v.enumerated().map { i, x in
                            CGPoint(x: 5 + CGFloat(i) * (g.size.width - 10) / CGFloat(v.count - 1), y: 6 + (1 - CGFloat((x - lo) / max(hi - lo, 0.001))) * (g.size.height - 12))
                        }
                        Path { path in path.addLines(p) }.stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        if let l = p.last { Circle().fill(color).frame(width: 9, height: 9).position(l) }
                    }
                    .frame(height: 70)
                }
            }
        }
    }
}

/// On a workout's page: what the strap recorded at the same time, and whose calories count.
struct WhoopWorkoutLine: View {
    @EnvironmentObject var store: Store
    @ObservedObject var whoop = WhoopStore.shared
    var workout: Workout

    static func details(_ w: WhoopWorkout) -> String {
        var p = [DF.string(w.date, "HH:mm"), LF("{0} мин", fmt(w.min))]
        if let k = w.kcal { p.append(LF("{0} ккал", fmt(k))) }
        if let a = w.avg { p.append(w.max.map { LF("пульс {0}, до {1}", fmt(a), fmt($0)) } ?? LF("пульс {0}", fmt(a))) }
        if let d = w.km { p.append(LF("{0} км", fmt(d, 2))) }
        return p.joined(separator: " · ")
    }

    var body: some View {
        if whoop.connected, let w = store.whoopMatch(workout) {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(LF("{0} на браслете", w.kind)).font(F.headline).foregroundStyle(Theme.text)
                        Spacer()
                        WhoopTag()
                    }
                    Text(LF("Нагрузка {0}", WhoopUI.num(w.strain, 1)) + " · " + Self.details(w)).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                    Text(workout.isSetBased ? L("В «Сожжено» идёт одна цифра — оценка Flante по твоим подходам и весу. Калории WHOOP сверху не добавляются.")
                                            : L("В «Сожжено» идёт цифра WHOOP: для кардио измеренный пульс точнее формулы."))
                        .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
