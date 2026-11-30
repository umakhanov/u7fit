import SwiftUI
import HealthKit

// Apple Health as a data source: Apple Watch and any ring / watch whose own app writes to Health
// (Oura, Ultrahuman, RingConn, Garmin, Amazfit, Mi Band, Huawei, Polar, Withings, Coros…).

struct HealthSleep {
    var start: Date
    var end: Date
    var asleepMin: Double
    var deep: Double
    var rem: Double
    var core: Double
    var wakeUps: Int
    var source: String
    var awake: Double = 0
    var segs: [[Int]] = []
}

final class HealthManager: ObservableObject {
    static let shared = HealthManager()

    enum Status: Equatable { case off, asking, syncing, ok, noData, failed(String) }

    @Published var status: Status = .off
    @Published var enabled: Bool = UserDefaults.standard.bool(forKey: "flante.health.on") {
        didSet { UserDefaults.standard.set(enabled, forKey: "flante.health.on") }
    }
    @Published var lastSync: Date? = nil
    @Published var sources: [String] = UserDefaults.standard.stringArray(forKey: "flante.health.sources") ?? []

    private let hs = HKHealthStore()
    private var busy = false

    private var readTypes: Set<HKObjectType> {
        var s = Set<HKObjectType>()
        for id in [HKQuantityTypeIdentifier.heartRate, .restingHeartRate, .heartRateVariabilitySDNN, .activeEnergyBurned,
                   .respiratoryRate, .oxygenSaturation, .vo2Max] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { s.insert(t) }
        }
        s.insert(HKObjectType.workoutType())
        if #available(iOS 16.0, *), let t = HKObjectType.quantityType(forIdentifier: .appleSleepingWristTemperature) { s.insert(t) }
        if let t = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { s.insert(t) }
        return s
    }

    /// Shows the system permission sheet, then pulls the last days.
    func connect(store: Store) {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = .failed(L("На этом устройстве нет приложения «Здоровье»."))
            return
        }
        status = .asking
        hs.requestAuthorization(toShare: [], read: readTypes) { [weak self] ok, err in
            DispatchQueue.main.async {
                guard let self else { return }
                if let err {
                    let text = err.localizedDescription
                    self.status = .failed(text.lowercased().contains("entitlement")
                        ? L("Эта установка Flante не имеет доступа к «Здоровью». Зависит от способа установки приложения.")
                        : LF("Не получилось открыть «Здоровье»: {0}", "\(text)"))
                    return
                }
                guard ok else { self.status = .failed(L("Доступ к «Здоровью» не выдан.")); return }
                self.enabled = true
                Task { await self.sync(store: store) }
            }
        }
    }

    func disconnect() {
        enabled = false
        status = .off
        sources = []
        UserDefaults.standard.removeObject(forKey: "flante.health.sources")
    }

    func syncIfEnabled(store: Store) {
        guard enabled else { return }
        Task { await sync(store: store) }
    }

    private func samples(_ type: HKSampleType, from: Date) async -> [HKSample] {
        await withCheckedContinuation { cont in
            let pred = HKQuery.predicateForSamples(withStart: from, end: Date(), options: [])
            let q = HKSampleQuery(sampleType: type, predicate: pred, limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, res, _ in
                cont.resume(returning: res ?? [])
            }
            hs.execute(q)
        }
    }

    @MainActor
    func sync(store: Store) async {
        guard enabled, !busy, HKHealthStore.isHealthDataAvailable() else { return }
        busy = true
        defer { busy = false }
        if status != .ok { status = .syncing }
        let cal = Calendar.current
        // first syncs pull a month so baselines, the calendar and trends have something to stand on
        let back = (store.db.hr ?? [:]).values.filter { $0.nightRest != nil }.count < 14 ? 30 : 3
        let from = cal.startOfDay(for: Date().adding(days: -back))
        let bpmUnit = HKUnit.count().unitDivided(by: .minute())
        var names = Set<String>()

        // calories burned by movement, as the watch or ring counted them
        // (asking again is silent when access was already decided; it only shows a sheet for the new data type)
        _ = try? await hs.requestAuthorization(toShare: [], read: readTypes)
        var active: [String: Double] = [:]
        if let t = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) {
            for s in await samples(t, from: from) {
                guard let q = s as? HKQuantitySample else { continue }
                active[Store.activeDayKey(q.startDate), default: 0] += q.quantity.doubleValue(for: .kilocalorie())
            }
        }
        if !active.isEmpty { store.setActiveKcal(active) }

        // pulse -> per-minute averages
        var hr: [String: [Int: (Int, Int)]] = [:]
        if let t = HKObjectType.quantityType(forIdentifier: .heartRate) {
            for s in await samples(t, from: from) {
                guard let q = s as? HKQuantitySample else { continue }
                let v = Int(q.quantity.doubleValue(for: bpmUnit).rounded())
                guard v >= 30, v <= 230 else { continue }
                let key = Store.hrDayKey(q.startDate)
                let idx = cal.component(.hour, from: q.startDate) * 60 + cal.component(.minute, from: q.startDate)
                let old = hr[key]?[idx] ?? (0, 0)
                hr[key, default: [:]][idx] = (old.0 + v, old.1 + 1)
                names.insert(q.sourceRevision.source.name)
            }
        }
        var hrAvg: [String: [Int: Int]] = [:]
        for (k, m) in hr { hrAvg[k] = m.mapValues { $0.0 / max($0.1, 1) } }

        // resting pulse and HRV per day (night values belong to the day you wake up on)
        var rest: [String: Double] = [:]
        if let t = HKObjectType.quantityType(forIdentifier: .restingHeartRate) {
            for s in await samples(t, from: from) {
                guard let q = s as? HKQuantitySample else { continue }
                rest[Store.hrDayKey(q.startDate)] = q.quantity.doubleValue(for: bpmUnit)
            }
        }
        var sdnn: [String: (Double, Double)] = [:]
        if let t = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) {
            for s in await samples(t, from: from.addingTimeInterval(-6 * 3600)) {
                guard let q = s as? HKQuantitySample else { continue }
                let h = cal.component(.hour, from: q.startDate)
                let day = h >= 21 ? q.startDate.adding(days: 1) : q.startDate
                guard h >= 21 || h < 11 else { continue }
                let key = Store.hrDayKey(day)
                let old = sdnn[key] ?? (0, 0)
                sdnn[key] = (old.0 + q.quantity.doubleValue(for: .secondUnit(with: .milli)), old.1 + 1)
            }
        }

        // sleep: for each night take the source that recorded the most sleep
        var sleep: [String: HealthSleep] = [:]
        if let t = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            let all = (await samples(t, from: from.addingTimeInterval(-8 * 3600))).compactMap { $0 as? HKCategorySample }
            for b in 0...back {
                let day = cal.startOfDay(for: Date().adding(days: -b))
                let lo = day.addingTimeInterval(-6 * 3600), hi = day.addingTimeInterval(15 * 3600)
                let night = all.filter { $0.endDate > lo && $0.endDate <= hi }
                var best: HealthSleep? = nil
                for (src, list) in Dictionary(grouping: night, by: { $0.sourceRevision.source.name }) {
                    var asleep = 0.0, deep = 0.0, rem = 0.0, core = 0.0, wakes = 0, awake = 0.0
                    var first: Date? = nil, last: Date? = nil
                    let base = day.addingTimeInterval(-3 * 3600)          // 21:00 the evening before
                    var segs: [[Int]] = []
                    for s in list.sorted(by: { $0.startDate < $1.startDate }) {
                        let min = s.endDate.timeIntervalSince(s.startDate) / 60
                        let a = Int((s.startDate.timeIntervalSince(base) / 60).rounded()), b = Int((s.endDate.timeIntervalSince(base) / 60).rounded())
                        switch s.value {
                        case 1, 3, 4, 5:
                            asleep += min
                            if s.value == 4 { deep += min } else if s.value == 5 { rem += min } else if s.value == 3 { core += min }
                            if first == nil || s.startDate < first! { first = s.startDate }
                            if last == nil || s.endDate > last! { last = s.endDate }
                            if b > a { segs.append([a, b, s.value]) }
                        case 2:
                            if min >= 2 { wakes += 1 }
                            awake += min
                            if b > a { segs.append([a, b, 2]) }
                        default: break
                        }
                    }
                    guard asleep >= 30, let a = first, let b = last else { continue }
                    if best == nil || asleep > best!.asleepMin {
                        // awake parts that fall outside the sleep window (getting up, before bed) are not «awake in bed»
                        let lo = Int((a.timeIntervalSince(base) / 60).rounded()), hi = Int((b.timeIntervalSince(base) / 60).rounded())
                        let inside = segs.filter { $0[1] > lo && $0[0] < hi }
                        let awakeIn = inside.filter { $0[2] == 2 }.reduce(0) { $0 + Double(min($1[1], hi) - max($1[0], lo)) }
                        best = HealthSleep(start: a, end: b, asleepMin: asleep, deep: deep, rem: rem, core: core, wakeUps: wakes, source: src,
                                           awake: awakeIn, segs: inside)
                    }
                }
                if let best { sleep[Store.hrDayKey(day)] = best; names.insert(best.source) }
            }
        }

        // night vitals: breathing rate and blood oxygen (WHOOP, Oura, Apple Watch write them once per night)
        func nightAvg(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, scale: Double = 1) async -> [String: Double] {
            guard let t = HKObjectType.quantityType(forIdentifier: id) else { return [:] }
            var acc: [String: (Double, Double)] = [:]
            for s in await samples(t, from: from.addingTimeInterval(-6 * 3600)) {
                guard let q = s as? HKQuantitySample else { continue }
                let h = cal.component(.hour, from: q.startDate)
                let day = h >= 18 ? q.startDate.adding(days: 1) : q.startDate
                let key = Store.hrDayKey(day)
                let old = acc[key] ?? (0, 0)
                acc[key] = (old.0 + q.quantity.doubleValue(for: unit) * scale, old.1 + 1)
                names.insert(q.sourceRevision.source.name)
            }
            return acc.mapValues { $0.0 / max($0.1, 1) }
        }
        var extra = HealthExtra()
        extra.resp = await nightAvg(.respiratoryRate, HKUnit.count().unitDivided(by: .minute()))
        extra.spo2 = await nightAvg(.oxygenSaturation, .percent(), scale: 100)
        if #available(iOS 16.0, *) { extra.temp = await nightAvg(.appleSleepingWristTemperature, .degreeCelsius()) }
        if let t = HKObjectType.quantityType(forIdentifier: .vo2Max) {
            let u = HKUnit(from: "ml/kg*min")
            for s in await samples(t, from: Date().adding(days: -60)) {
                guard let q = s as? HKQuantitySample else { continue }
                extra.vo2[Store.hrDayKey(q.startDate)] = q.quantity.doubleValue(for: u)
            }
        }
        extra.kcal = active
        // workouts the watch recorded (WHOOP «activities», Apple Watch workouts, Garmin…)
        for s in await samples(HKObjectType.workoutType(), from: from) {
            guard let w = s as? HKWorkout else { continue }
            var kcal: Double? = nil
            if let t = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) {
                kcal = w.statistics(for: t)?.sumQuantity()?.doubleValue(for: .kilocalorie())
            }
            if kcal == nil { kcal = w.totalEnergyBurned?.doubleValue(for: .kilocalorie()) }
            var avg: Double? = nil
            if let t = HKObjectType.quantityType(forIdentifier: .heartRate) {
                avg = w.statistics(for: t)?.averageQuantity()?.doubleValue(for: bpmUnit)
            }
            let act = HealthAct(start: w.startDate, min: (w.duration / 60).rounded(), kcal: kcal.map { $0.rounded() },
                                avgHR: avg.map { $0.rounded() }, kind: HealthManager.actName(w.workoutActivityType),
                                src: w.sourceRevision.source.name)
            extra.acts[Store.hrDayKey(w.startDate), default: []].append(act)
            names.insert(act.src)
        }

        let got = !hrAvg.isEmpty || !sleep.isEmpty || !rest.isEmpty || !extra.isEmpty
        if got {
            store.mergeHealth(hr: hrAvg, sleep: sleep, sdnn: sdnn.mapValues { $0.0 / max($0.1, 1) }, rest: rest, extra: extra)
            sources = names.sorted()
            UserDefaults.standard.set(sources, forKey: "flante.health.sources")
        }
        lastSync = Date()
        status = got ? .ok : .noData
    }
}

struct HealthExtra {
    var resp: [String: Double] = [:]
    var spo2: [String: Double] = [:]
    var vo2: [String: Double] = [:]
    var temp: [String: Double] = [:]
    var kcal: [String: Double] = [:]
    var acts: [String: [HealthAct]] = [:]
    var isEmpty: Bool { resp.isEmpty && spo2.isEmpty && vo2.isEmpty && temp.isEmpty && kcal.isEmpty && acts.isEmpty }
    var keys: Set<String> { Set(resp.keys).union(spo2.keys).union(vo2.keys).union(temp.keys).union(kcal.keys).union(acts.keys) }
}

extension HealthManager {
    static func actName(_ t: HKWorkoutActivityType) -> String {
        switch t {
        case .running: return L("Бег")
        case .walking: return L("Ходьба")
        case .hiking: return L("Поход")
        case .cycling: return L("Велосипед")
        case .swimming: return L("Плавание")
        case .traditionalStrengthTraining, .functionalStrengthTraining: return L("Силовая")
        case .highIntensityIntervalTraining: return L("Интервальная")
        case .crossTraining: return L("Кросс-тренинг")
        case .yoga: return L("Йога")
        case .boxing, .kickboxing, .martialArts, .wrestling: return L("Единоборства")
        case .soccer: return L("Футбол")
        case .basketball: return L("Баскетбол")
        case .tennis: return L("Теннис")
        case .dance, .socialDance, .cardioDance: return L("Танцы")
        case .elliptical: return L("Эллипс")
        case .rowing: return L("Гребля")
        case .stairClimbing, .stairs: return L("Лестница")
        case .jumpRope: return L("Скакалка")
        case .coreTraining: return L("Пресс")
        case .flexibility, .cooldown: return L("Растяжка")
        default: return L("Активность")
        }
    }
}

extension Store {
    /// Writes Apple Health data into the same day records the Bluetooth band uses.
    func mergeHealth(hr: [String: [Int: Int]], sleep: [String: HealthSleep], sdnn: [String: Double], rest: [String: Double], extra: HealthExtra = HealthExtra()) {
        var all = db.hr ?? [:]
        let keys = Set(hr.keys).union(sleep.keys).union(sdnn.keys).union(rest.keys).union(extra.keys).sorted()
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        for key in keys {
            var d = all[key] ?? HRDay()
            if let m = hr[key], !m.isEmpty {
                var mins = d.mins ?? Array(repeating: 0, count: 1440)
                if mins.count != 1440 { mins = Array(repeating: 0, count: 1440) }
                for (i, v) in m where i >= 0 && i < 1440 { mins[i] = v }
                d.mins = mins
            }
            if let s = sleep[key], let day = f.date(from: key) {
                let base = Calendar.current.startOfDay(for: day).addingTimeInterval(-3 * 3600)   // 21:00 the day before
                d.sleepHK = true
                d.sleepSrc = s.source
                d.sleepStart = Int((s.start.timeIntervalSince(base) / 60).rounded())
                d.sleepEnd = Int((s.end.timeIntervalSince(base) / 60).rounded())
                d.sleepMin = s.asleepMin.rounded()
                d.wakeUps = s.wakeUps
                d.deep = s.deep > 0 ? s.deep.rounded() : nil
                d.rem = s.rem > 0 ? s.rem.rounded() : nil
                d.core = s.core > 0 ? s.core.rounded() : nil
                d.awake = s.awake.rounded()
                d.segs = s.segs.isEmpty ? nil : s.segs
            }
            if let v = sdnn[key] { d.sdnn = v }
            if let v = extra.resp[key] { d.resp = (v * 10).rounded() / 10 }
            if let v = extra.spo2[key] { d.spo2 = v.rounded() }
            if let v = extra.vo2[key] { d.vo2 = (v * 10).rounded() / 10 }
            if let v = extra.temp[key] { d.temp = (v * 100).rounded() / 100 }
            if let v = extra.kcal[key], v > 0 { d.hkKcal = v.rounded() }
            if let v = extra.acts[key] { d.acts = v.sorted { $0.start < $1.start } }
            let prevKey = f.date(from: key).map { Store.hrDayKey($0.adding(days: -1)) } ?? ""
            recalcDay(&d, prevMins: all[prevKey]?.mins)
            if let r = rest[key] {
                d.hkRest = r.rounded()
                // the watch saw the whole night; our own estimate needs most of the night recorded
                let prev = all[prevKey]?.mins ?? []
                let nightMins = (prev.count == 1440 ? prev[1260..<1440].filter { $0 > 0 }.count : 0)
                    + (d.mins.map { $0[0..<660].filter { $0 > 0 }.count } ?? 0)
                if d.nightRest == nil || nightMins < 240 { d.nightRest = r }
                if d.rest == 0 { d.rest = r }
            }
            all[key] = d
        }
        // per-minute pulse is kept for a week only (it is big and goes to sync)
        let keep = Store.hrDayKey(Date().adding(days: -7))
        for (k, v) in all where k < keep && v.mins != nil { var x = v; x.mins = nil; all[k] = x }
        if all != (db.hr ?? [:]) { db.hr = all }
    }
}

// MARK: - UI

struct HealthSourceCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var health = HealthManager.shared

    private var line: String {
        switch health.status {
        case .asking: return L("Жду разрешения…")
        case .syncing: return L("Загружаю данные…")
        case .ok: return health.sources.isEmpty ? L("Подключено") : L("Данные от: ") + health.sources.prefix(3).joined(separator: ", ")
        case .noData: return L("Подключено, но данных пока нет. Проверь, что в «Здоровье» → Доступ → Flante включены пульс и сон, и что часы уже записали данные.")
        case .failed(let t): return t
        case .off: return health.enabled ? L("Подключено") : L("Apple Watch и всё, что пишет в «Здоровье»: Oura, Ultrahuman, RingConn, Garmin, Amazfit, Mi Band, Huawei, Polar, Withings.")
        }
    }

    private var isFailed: Bool { if case .failed = health.status { return true }; return false }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: S.m) {
                HStack(spacing: 14) {
                    Image(systemName: "applewatch").font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(health.enabled ? Theme.onAccent : Theme.accent)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(health.enabled ? Theme.accent : Theme.accent.opacity(0.15)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Apple Watch, кольца и часы")).font(F.headline).foregroundStyle(Theme.text)
                        Text(L("через приложение «Здоровье»")).font(F.caption).foregroundStyle(Theme.text3)
                    }
                    Spacer()
                    if health.enabled {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.good)
                    }
                }
                Text(line).font(F.sub)
                    .foregroundStyle(isFailed ? Theme.bad : Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
                if health.enabled {
                    HStack(spacing: 10) {
                        SecondaryButton(title: health.status == .syncing ? L("Обновляю…") : L("Обновить")) { haptic(); health.syncIfEnabled(store: store) }
                        Button(role: .destructive) { haptic(); health.disconnect() } label: {
                            Text(L("Отключить")).font(F.sub.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }
                } else {
                    PrimaryButton(title: health.status == .asking ? L("Жду…") : L("Подключить «Здоровье»"), icon: "heart.text.square",
                                  enabled: health.status != .asking) { haptic(.medium); health.connect(store: store) }
                }
            }
        }
    }
}

/// Short per-brand hints: how to make a watch or ring send its data here.
struct BrandGuide: View {
    @State private var open: String? = nil
    private let brands: [(String, String, String)] = [
        ("Apple Watch", "applewatch", L("Ничего настраивать не нужно: часы сами пишут в «Здоровье». Просто нажми «Подключить „Здоровье“» выше.")),
        ("Oura, Ultrahuman, RingConn", "circle.circle", L("Кольца. В приложении кольца открой настройки, найди Apple Health («Здоровье») и включи передачу пульса и сна. Потом подключи «Здоровье» здесь.")),
        ("Garmin", "figure.run", L("В Garmin Connect: Ещё → Настройки → Подключённые приложения → Apple Health. Для живого пульса на тренировке включи на часах «Трансляцию пульса» и добавь их по Bluetooth.")),
        (L("Amazfit и Xiaomi Mi Band"), "applewatch.side.right", L("В Zepp или Mi Fitness: Профиль → Добавить аккаунты → Apple Health. Для живого пульса включи на браслете трансляцию пульса и добавь по Bluetooth.")),
        (L("Huawei и Honor"), "applewatch.watchface", L("В Huawei Health: Я → Настройки конфиденциальности → Apple Health. Живой пульс: на часах режим «Трансляция пульса», потом Bluetooth.")),
        ("Polar, Coros, Suunto, Wahoo", "heart.circle", L("Часы и нагрудные датчики этих марок отдают пульс по Bluetooth: нажми «Найти устройство». Сон и историю — через их приложение и «Здоровье».")),
        (L("Withings, Samsung, Fitbit и другие"), "ellipsis.circle", L("Если приложение часов умеет Apple Health — включи его там и подключи «Здоровье». Если умеет только трансляцию пульса — добавь по Bluetooth. Часы без того и другого подключить нельзя."))
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: S.s) {
            Text(L("Как подключить свои")).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
            VStack(spacing: 0) {
                ForEach(Array(brands.enumerated()), id: \.offset) { i, b in
                    if i > 0 { RowDivider() }
                    Button {
                        haptic()
                        withAnimation(.spring(response: 0.3)) { open = open == b.0 ? nil : b.0 }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 12) {
                                Image(systemName: b.1).foregroundStyle(Theme.accent).frame(width: 24)
                                Text(b.0).font(F.body.weight(.medium)).foregroundStyle(Theme.text)
                                Spacer()
                                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text3)
                                    .rotationEffect(.degrees(open == b.0 ? 180 : 0))
                            }
                            if open == b.0 {
                                Text(b.2).font(F.sub).foregroundStyle(Theme.text2)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        .padding(.horizontal, S.m).padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
            Text(L("Названия пунктов в приложениях часов могут отличаться — ищи слова Apple Health или «Здоровье»."))
                .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
        }
    }
}
