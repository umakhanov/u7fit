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
        for id in [HKQuantityTypeIdentifier.heartRate, .restingHeartRate, .heartRateVariabilitySDNN, .activeEnergyBurned] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { s.insert(t) }
        }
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
        let from = cal.startOfDay(for: Date().adding(days: -3))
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
            for back in 0...3 {
                let day = cal.startOfDay(for: Date().adding(days: -back))
                let lo = day.addingTimeInterval(-6 * 3600), hi = day.addingTimeInterval(15 * 3600)
                let night = all.filter { $0.endDate > lo && $0.endDate <= hi }
                var best: HealthSleep? = nil
                for (src, list) in Dictionary(grouping: night, by: { $0.sourceRevision.source.name }) {
                    var asleep = 0.0, deep = 0.0, rem = 0.0, core = 0.0, wakes = 0
                    var first: Date? = nil, last: Date? = nil
                    for s in list {
                        let min = s.endDate.timeIntervalSince(s.startDate) / 60
                        switch s.value {
                        case 1, 3, 4, 5:
                            asleep += min
                            if s.value == 4 { deep += min } else if s.value == 5 { rem += min } else if s.value == 3 { core += min }
                            if first == nil || s.startDate < first! { first = s.startDate }
                            if last == nil || s.endDate > last! { last = s.endDate }
                        case 2: if min >= 2 { wakes += 1 }
                        default: break
                        }
                    }
                    guard asleep >= 30, let a = first, let b = last else { continue }
                    if best == nil || asleep > best!.asleepMin {
                        best = HealthSleep(start: a, end: b, asleepMin: asleep, deep: deep, rem: rem, core: core, wakeUps: wakes, source: src)
                    }
                }
                if let best { sleep[Store.hrDayKey(day)] = best; names.insert(best.source) }
            }
        }

        let got = !hrAvg.isEmpty || !sleep.isEmpty || !rest.isEmpty
        if got {
            store.mergeHealth(hr: hrAvg, sleep: sleep, sdnn: sdnn.mapValues { $0.0 / max($0.1, 1) }, rest: rest)
            sources = names.sorted()
            UserDefaults.standard.set(sources, forKey: "flante.health.sources")
        }
        lastSync = Date()
        status = got ? .ok : .noData
    }
}

extension Store {
    /// Writes Apple Health data into the same day records the Bluetooth band uses.
    func mergeHealth(hr: [String: [Int: Int]], sleep: [String: HealthSleep], sdnn: [String: Double], rest: [String: Double]) {
        var all = db.hr ?? [:]
        let keys = Set(hr.keys).union(sleep.keys).union(sdnn.keys).union(rest.keys).sorted()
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
            }
            if let v = sdnn[key] { d.sdnn = v }
            let prevKey = f.date(from: key).map { Store.hrDayKey($0.adding(days: -1)) } ?? ""
            recalcDay(&d, prevMins: all[prevKey]?.mins)
            if let r = rest[key], d.nightRest == nil { d.nightRest = r }
            if let r = rest[key], d.rest == 0 { d.rest = r }
            all[key] = d
        }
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
