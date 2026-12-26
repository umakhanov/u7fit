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

    /// What really arrived: data kind → source («Name|bundle») → time of the newest record.
    @Published var feed: [String: [String: Double]] = (UserDefaults.standard.dictionary(forKey: "flante.health.feed") as? [String: [String: Double]]) ?? [:]
    /// Newest weigh-in from a smart scale.
    @Published var scale: (kg: Double, date: Date, src: String)? = nil

    private var seen: [String: [String: Double]] = [:]
    private func note(_ kind: Datum, _ s: HKSample) {
        let watch = (s.sourceRevision.productType ?? "").hasPrefix("Watch")
        let key = (watch ? "Apple Watch" : s.sourceRevision.source.name) + "|" + s.sourceRevision.source.bundleIdentifier
        let t = s.endDate.timeIntervalSince1970
        if t > seen[kind.rawValue]?[key] ?? 0 { seen[kind.rawValue, default: [:]][key] = t }
    }
    /// A watch or a ring, not the iPhone's own estimate.
    private static func wearable(_ s: HKSample) -> Bool {
        (s.sourceRevision.productType ?? "").hasPrefix("Watch") || !s.sourceRevision.source.bundleIdentifier.hasPrefix("com.apple.")
    }

    private let hs = HKHealthStore()
    private var busy = false

    private var readTypes: Set<HKObjectType> {
        var s = Set<HKObjectType>()
        for id in [HKQuantityTypeIdentifier.heartRate, .restingHeartRate, .heartRateVariabilitySDNN, .activeEnergyBurned,
                   .respiratoryRate, .oxygenSaturation, .vo2Max, .stepCount, .distanceWalkingRunning, .flightsClimbed,
                   .appleExerciseTime, .walkingHeartRateAverage, .bodyMass] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { s.insert(t) }
        }
        if #available(iOS 16.0, *), let t = HKObjectType.quantityType(forIdentifier: .heartRateRecoveryOneMinute) { s.insert(t) }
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
        feed = [:]
        scale = nil
        UserDefaults.standard.removeObject(forKey: "flante.health.sources")
        UserDefaults.standard.removeObject(forKey: "flante.health.feed")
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

    /// Day totals. Health itself removes the overlap between a phone, a watch and a ring, so one step counts once.
    private func daily(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, from: Date) async -> [String: Double] {
        guard let t = HKObjectType.quantityType(forIdentifier: id) else { return [:] }
        return await withCheckedContinuation { cont in
            let q = HKStatisticsCollectionQuery(quantityType: t, quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: Date(), options: []),
                                                options: .cumulativeSum, anchorDate: Calendar.current.startOfDay(for: from), intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, res, _ in
                var out: [String: Double] = [:]
                res?.enumerateStatistics(from: from, to: Date()) { s, _ in
                    if let v = s.sumQuantity()?.doubleValue(for: unit), v > 0 { out[Store.hrDayKey(s.startDate)] = v }
                }
                cont.resume(returning: out)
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
        seen = [:]

        // calories burned by movement, as the watch or ring counted them
        // (asking again is silent when access was already decided; it only shows a sheet for the new data type)
        _ = try? await hs.requestAuthorization(toShare: [], read: readTypes)
        let active = await daily(.activeEnergyBurned, .kilocalorie(), from: from)
        var watchDays = Set<String>()
        if let t = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) {
            for s in await samples(t, from: from) where HealthManager.wearable(s) { note(.kcal, s); watchDays.insert(Store.hrDayKey(s.startDate)) }
        }
        if !active.isEmpty { store.setActiveKcal(active) }
        if let t = HKObjectType.quantityType(forIdentifier: .stepCount) {
            for s in await samples(t, from: Date().adding(days: -2)) where HealthManager.wearable(s) { note(.steps, s) }
        }
        let steps = await daily(.stepCount, .count(), from: from)
        for (k, v) in steps { if let d = Store.hrKey.date(from: k) { store.setSteps(v, for: d) } }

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
                note(.pulse, q)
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
                note(.rest, q)
            }
        }
        var hrvBy: [String: [String: (Double, Double)]] = [:]     // day → source → sum, count
        if let t = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) {
            for s in await samples(t, from: from.addingTimeInterval(-6 * 3600)) {
                guard let q = s as? HKQuantitySample else { continue }
                let h = cal.component(.hour, from: q.startDate)
                let day = h >= 21 ? q.startDate.adding(days: 1) : q.startDate
                guard h >= 21 || h < 11 else { continue }
                let key = Store.hrDayKey(day)
                let src = q.sourceRevision.source.bundleIdentifier
                let old = hrvBy[key]?[src] ?? (0, 0)
                hrvBy[key, default: [:]][src] = (old.0 + q.quantity.doubleValue(for: .secondUnit(with: .milli)), old.1 + 1)
                note(.hrv, q)
            }
        }

        // sleep: for each night take the source that recorded the most sleep
        var sleep: [String: HealthSleep] = [:]
        if let t = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            let all = (await samples(t, from: from.addingTimeInterval(-8 * 3600))).compactMap { $0 as? HKCategorySample }
            for s in all where [1, 3, 4, 5].contains(s.value) { note(.sleep, s); if s.value >= 3 { note(.stages, s) } }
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
                    // a source with real stages wins over a slightly longer record without them
                    let rich = deep + rem + core > 0, bestRich = best.map { $0.deep + $0.rem + $0.core > 0 } ?? false
                    if best == nil || (rich == bestRich ? asleep > best!.asleepMin : (rich ? asleep > best!.asleepMin * 0.8 : asleep > best!.asleepMin / 0.8)) {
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
        func nightAvg(_ id: HKQuantityTypeIdentifier, _ kind: Datum, _ unit: HKUnit, scale: Double = 1) async -> [String: Double] {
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
                note(kind, q)
            }
            return acc.mapValues { $0.0 / max($0.1, 1) }
        }
        var extra = HealthExtra()
        extra.resp = await nightAvg(.respiratoryRate, .resp, HKUnit.count().unitDivided(by: .minute()))
        extra.spo2 = await nightAvg(.oxygenSaturation, .spo2, .percent(), scale: 100)
        if #available(iOS 16.0, *) { extra.temp = await nightAvg(.appleSleepingWristTemperature, .temp, .degreeCelsius()) }
        if let t = HKObjectType.quantityType(forIdentifier: .vo2Max) {
            let u = HKUnit(from: "ml/kg*min")
            for s in await samples(t, from: Date().adding(days: -60)) {
                guard let q = s as? HKQuantitySample else { continue }
                extra.vo2[Store.hrDayKey(q.startDate)] = q.quantity.doubleValue(for: u)
                note(.vo2, q)
            }
        }
        extra.kcal = active
        extra.watchDays = watchDays
        extra.hrvSrc = hrvBy.compactMapValues { $0.max { $0.value.1 < $1.value.1 }?.key }
        extra.dist = await daily(.distanceWalkingRunning, .meterUnit(with: .kilo), from: from)
        extra.floors = await daily(.flightsClimbed, .count(), from: from)
        extra.exMin = await daily(.appleExerciseTime, .minute(), from: from)
        if let t = HKObjectType.quantityType(forIdentifier: .walkingHeartRateAverage) {
            for s in await samples(t, from: from) { if let q = s as? HKQuantitySample { extra.walkHR[Store.hrDayKey(q.startDate)] = q.quantity.doubleValue(for: bpmUnit) } }
        }
        if #available(iOS 16.0, *), let t = HKObjectType.quantityType(forIdentifier: .heartRateRecoveryOneMinute) {
            for s in await samples(t, from: from) { if let q = s as? HKQuantitySample { extra.hrr[Store.hrDayKey(q.startDate)] = q.quantity.doubleValue(for: bpmUnit) } }
        }
        if let t = HKObjectType.quantityType(forIdentifier: .bodyMass), let q = (await samples(t, from: Date().adding(days: -30))).last as? HKQuantitySample {
            note(.weight, q)
            scale = ((q.quantity.doubleValue(for: .gramUnit(with: .kilo)) * 10).rounded() / 10, q.startDate, q.sourceRevision.source.name)
        }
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
            note(.workouts, w)
        }

        let got = !hrAvg.isEmpty || !sleep.isEmpty || !rest.isEmpty || !extra.isEmpty
        if got {
            store.mergeHealth(hr: hrAvg, sleep: sleep, sdnn: hrvBy.compactMapValues { $0.max { $0.value.1 < $1.value.1 }.map { $0.value.0 / max($0.value.1, 1) } }, rest: rest, extra: extra)
            sources = names.sorted()
            UserDefaults.standard.set(sources, forKey: "flante.health.sources")
        }
        var f = feed
        for (k, m) in seen { f[k, default: [:]].merge(m) { max($0, $1) } }
        feed = f
        UserDefaults.standard.set(f, forKey: "flante.health.feed")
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
    var watchDays = Set<String>()
    var hrvSrc: [String: String] = [:]
    var dist: [String: Double] = [:]
    var floors: [String: Double] = [:]
    var exMin: [String: Double] = [:]
    var hrr: [String: Double] = [:]
    var walkHR: [String: Double] = [:]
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
            if let v = sdnn[key] { d.sdnn = (v * 10).rounded() / 10; d.hrvSrc = extra.hrvSrc[key] }
            if let v = extra.dist[key] { d.dist = (v * 100).rounded() / 100 }
            if let v = extra.floors[key] { d.floors = v.rounded() }
            if let v = extra.exMin[key] { d.exMin = v.rounded() }
            if let v = extra.hrr[key] { d.hrr = v.rounded() }
            if let v = extra.walkHR[key] { d.walkHR = v.rounded() }
            if let v = extra.resp[key] { d.resp = (v * 10).rounded() / 10 }
            if let v = extra.spo2[key] { d.spo2 = v.rounded() }
            if let v = extra.vo2[key] { d.vo2 = (v * 10).rounded() / 10 }
            if let v = extra.temp[key] { d.temp = (v * 100).rounded() / 100 }
            if let v = extra.kcal[key], v > 0 { d.hkKcal = v.rounded(); d.hkWatch = extra.watchDays.contains(key) }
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
        for (k, v) in all where k < keep && (v.mins != nil || v.hv != nil) { var x = v; x.mins = nil; x.hv = nil; all[k] = x }
        if all != (db.hr ?? [:]) { db.hr = all }
    }
}
