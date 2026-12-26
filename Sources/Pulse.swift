import SwiftUI
import CoreBluetooth

// Heart-rate band support: any device that speaks the standard Bluetooth Heart Rate service (0x180D).
// The app only records pulse; strain, calories, sleep and recovery are computed here.

struct HRDay: Codable, Equatable {
    var mins: [Int]? = nil          // 1440 per-minute averages (0 = no data); kept for recent days only
    var n: Double = 0               // minutes with data
    var rest: Double = 0            // lowest 5-min average
    var avg: Double = 0
    var peak: Double = 0
    var zones: [Double] = [0, 0, 0, 0, 0]
    var kcal: Double = 0            // active kcal above resting
    var trimp: Double = 0
    var nightRest: Double? = nil    // lowest 5-min average during the night that ended this day
    var sleepMin: Double? = nil
    var sleepStart: Int? = nil      // minutes after 21:00 of the previous day
    var sleepEnd: Int? = nil
    var wakeUps: Int? = nil
    var sleepHR: Double? = nil
    var sleepHK: Bool? = nil        // sleep came from Apple Health (real stages), not estimated from pulse
    var sleepSrc: String? = nil
    var deep: Double? = nil
    var rem: Double? = nil
    var core: Double? = nil
    var sdnn: Double? = nil         // HRV from Apple Health (ms)
    var hrvMed: Double? = nil       // median of per-minute RMSSD inside the sleep window (Bluetooth band)
    var hrvSrc: String? = nil       // who wrote the HRV into «Здоровье»
    var hv: [Int]? = nil            // per-minute RMSSD 0:00–11:00, kept for two days only
    var hrv: Double? { sdnn ?? hrvMed ?? rmssd }
    /// HRV of different makers is measured differently (SDNN, RMSSD): only nights of the same kind are compared.
    var hrvKind: String { sdnn != nil ? "h:" + (hrvSrc ?? "") : (hrvMed != nil ? "b" : "old") }
    var rmssdSum: Double? = nil     // night HRV accumulator (ms)
    var rmssdN: Double? = nil
    var rmssd: Double? { (rmssdN ?? 0) > 0 ? (rmssdSum ?? 0) / (rmssdN ?? 1) : nil }
    var resp: Double? = nil         // breaths per minute during sleep (Apple Health)
    var spo2: Double? = nil         // blood oxygen during sleep, % (Apple Health)
    var vo2: Double? = nil          // VO₂ max, ml/kg/min (Apple Health, mostly Apple Watch)
    var hkRest: Double? = nil       // resting pulse as the watch/ring computed it
    var hkKcal: Double? = nil       // active energy the watch/ring counted for this day
    var acts: [HealthAct]? = nil    // workouts the watch/ring recorded (WHOOP activities, Apple Watch workouts…)
    var awake: Double? = nil        // minutes awake inside the sleep window (Apple Health)
    var segs: [[Int]]? = nil        // sleep timeline: [start, end, kind] minutes after 21:00; kind 1 asleep, 2 awake, 3 light, 4 deep, 5 REM
    var bouts: [PulseBout]? = nil   // stretches of raised pulse, 10 minutes or longer
    var hkWatch: Bool? = nil        // active energy came from a watch or ring, not from the phone itself
    var dist: Double? = nil         // km on foot (Apple Health)
    var floors: Double? = nil
    var exMin: Double? = nil        // exercise minutes (Apple Watch)
    var hrr: Double? = nil          // pulse drop in the first minute after exercise (Apple Watch)
    var walkHR: Double? = nil       // average walking pulse
    var temp: Double? = nil         // wrist temperature during sleep, °C (Apple Watch)
}

/// One effort found by pulse. `kind` is what the person said it was.
struct PulseBout: Codable, Equatable, Hashable, Identifiable {
    var start: Int                  // minute of the day
    var end: Int
    var load: Double
    var peak: Int
    var kind: String? = nil
    var steps: Double? = nil
    var id: Int { start }
    var minutes: Double { Double(end - start) }
    /// The person's answer, else steps: 60+ a minute means walking or running.
    var effective: BodyMath.Kind? {
        if let k = kind.flatMap({ BodyMath.Kind(rawValue: $0) }) { return k }
        if let s = steps, minutes > 0, s / minutes >= 60 { return .cardio }
        return nil
    }
}

struct HealthAct: Codable, Equatable, Hashable {
    var start: Date
    var min: Double
    var kcal: Double?
    var avgHR: Double?
    var kind: String
    var src: String
}

extension Store {
    static let hrKey: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func hrDayKey(_ d: Date) -> String { hrKey.string(from: d) }

    var hrMax: Double { 208 - 0.7 * Double(age) }

    func hrDay(_ day: Date) -> HRDay? { db.hr?[Store.hrDayKey(day)] }

    /// Typical resting pulse: median of the last days' lowest values.
    var hrBaseline: Double {
        let vals = (db.hr ?? [:]).values.filter { $0.n >= 30 && $0.rest > 30 }.map { $0.nightRest ?? $0.rest }.sorted()
        guard !vals.isEmpty else { return 60 }
        return vals[vals.count / 2]
    }

    private func lowest5(_ m: ArraySlice<Int>) -> Double? {
        let a = Array(m)
        guard a.count >= 5 else { return nil }
        var best: Double? = nil
        for i in 0...(a.count - 5) {
            let w = a[i..<(i + 5)]
            if w.contains(where: { $0 <= 0 }) { continue }
            let v = Double(w.reduce(0, +)) / 5
            if best == nil || v < best! { best = v }
        }
        return best
    }

    /// Stores one minute of pulse and refreshes the day's numbers.
    func addHR(minute bpm: Int, at date: Date, rmssd: Double?) {
        guard bpm >= 30, bpm <= 230 else { return }
        var all = db.hr ?? [:]
        let key = Store.hrDayKey(date)
        var d = all[key] ?? HRDay()
        var mins = d.mins ?? Array(repeating: 0, count: 1440)
        if mins.count != 1440 { mins = Array(repeating: 0, count: 1440) }
        let cal = Calendar.current
        let idx = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        mins[idx] = bpm
        d.mins = mins
        if let rmssd, idx < 660 {            // night part of the day
            var hv = d.hv ?? []
            if hv.count != 660 { hv = Array(repeating: 0, count: 660) }
            hv[idx] = Int(rmssd.rounded())
            d.hv = hv
        }
        let prev = all[Store.hrDayKey(date.adding(days: -1))]?.mins
        recalcDay(&d, prevMins: prev)
        all[key] = d
        // keep per-minute data for a week, summaries for a year
        let keep = Store.hrDayKey(date.adding(days: -7))
        let drop = Store.hrDayKey(date.adding(days: -365))
        for (k, v) in all where k < keep && (v.mins != nil || v.hv != nil) { var x = v; x.mins = nil; x.hv = nil; all[k] = x }
        let keepHV = Store.hrDayKey(date.adding(days: -2))
        for (k, v) in all where k < keepHV && v.hv != nil { var x = v; x.hv = nil; all[k] = x }
        for k in all.keys where k < drop { all[k] = nil }
        db.hr = all
    }

    func recalcDay(_ d: inout HRDay, prevMins: [Int]?) {
        recalcPulse(&d, prevMins: prevMins)
        guard let hv = d.hv, hv.count == 660 else { return }
        // sleep window in minutes of this day; the evening before isn't kept
        let a = max(0, (d.sleepStart ?? 180) - 180), b = min(660, max(a, (d.sleepEnd ?? 660) - 180))
        d.hrvMed = BodyMath.nightHRV(Array(hv[a..<b]))
    }

    var vo2Now: Double {
        (db.hr ?? [:]).filter { $0.value.vo2 != nil }.max { $0.key < $1.key }?.value.vo2
            ?? BodyMath.typicalVO2(age: age, male: db.profile.sex == .male)
    }

    func boutKcal(_ b: PulseBout, vo2: Double? = nil, minutes: Double? = nil, kind: BodyMath.Kind? = nil) -> Double {
        BodyMath.boutKcal(minutes: minutes ?? b.minutes, load: b.load, weight: currentWeight, vo2: vo2 ?? vo2Now, kind: kind ?? b.effective)
    }

    /// The person says what an effort was; calories of the day follow.
    func labelBout(_ day: Date, start: Int, kind: BodyMath.Kind?) {
        let key = Store.hrDayKey(day)
        guard var d = db.hr?[key], var list = d.bouts, let i = list.firstIndex(where: { $0.start == start }) else { return }
        list[i].kind = kind?.rawValue
        d.bouts = list
        d.kcal = list.reduce(0) { $0 + boutKcal($1, vo2: d.vo2) }.rounded()
        db.hr?[key] = d
    }

    func setBoutSteps(_ key: String, start: Int, end: Int, steps: Double) {
        guard var d = db.hr?[key], var list = d.bouts, let i = list.firstIndex(where: { $0.start == start && $0.end == end }), list[i].steps != steps else { return }
        list[i].steps = steps
        d.bouts = list
        d.kcal = list.reduce(0) { $0 + boutKcal($1, vo2: d.vo2) }.rounded()
        db.hr?[key] = d
    }

    /// Days recorded before 7.19 get the new, stricter calculation while their minutes are still here.
    func upgradeHR() {
        guard var all = db.hr else { return }
        var changed = false
        for (k, v) in all where v.mins != nil && v.bouts == nil {
            var d = v
            let prev = Store.hrKey.date(from: k).map { Store.hrDayKey($0.adding(days: -1)) }.flatMap { all[$0]?.mins }
            recalcDay(&d, prevMins: prev)
            all[k] = d
            changed = true
        }
        if changed { db.hr = all }
    }

    private func recalcPulse(_ d: inout HRDay, prevMins: [Int]?) {
        guard let mins = d.mins else { return }
        let have = mins.filter { $0 > 0 }
        d.n = Double(have.count)
        guard !have.isEmpty else { return }
        d.avg = Double(have.reduce(0, +)) / Double(have.count)
        d.peak = Double(have.max() ?? 0)
        d.rest = lowest5(mins[0...]) ?? Double(have.min() ?? 60)
        let rest = min(hrBaseline, d.rest > 30 ? d.rest : hrBaseline)
        let span = max(hrMax - rest, 40)
        let male = db.profile.sex == .male
        var zones = [0.0, 0, 0, 0, 0]
        for v in have {
            let r = max(0, min(1, (Double(v) - rest) / span))
            if r >= 0.5 { zones[min(4, Int((r - 0.5) * 10 + 1e-9))] += 1 }
        }
        d.zones = zones
        d.trimp = BodyMath.trimp(mins, rest: rest, max: hrMax, male: male)
        // efforts keep the person's answers when their edges move a little
        let old = d.bouts ?? []
        d.bouts = BodyMath.bouts(mins, rest: rest, max: hrMax).map { b in
            let same = old.filter { min($0.end, b.end) - max($0.start, b.start) > 0 }
                .max { min($0.end, b.end) - max($0.start, b.start) < min($1.end, b.end) - max($1.start, b.start) }
            return PulseBout(start: b.start, end: b.end, load: b.load, peak: b.peak, kind: same?.kind,
                             steps: same?.start == b.start && same?.end == b.end ? same?.steps : nil)
        }
        d.kcal = (d.bouts ?? []).reduce(0) { $0 + boutKcal($1, vo2: d.vo2) }.rounded()
        // night = 21:00 yesterday ... 11:00 today
        var night: [Int] = []
        if let p = prevMins, p.count == 1440 { night += p[1260..<1440] }
        night += mins[0..<660]
        let nightHave = night.filter { $0 > 0 }
        if nightHave.count >= 60, let low = lowest5(night[0...]) {
            d.nightRest = low
            if d.sleepHK == true {
                // sleep times came from the watch; pulse during that window is ours
                if let a = d.sleepStart, let b = d.sleepEnd, a >= 0, b < night.count, b > a {
                    let hrs = night[a...b].filter { $0 > 0 }
                    d.sleepHR = hrs.count >= 30 ? Double(hrs.reduce(0, +)) / Double(hrs.count) : nil
                }
                return
            }
            let limit = low + max(6, 0.1 * (hrMax - low))
            let asleep = night.map { $0 > 0 && Double($0) <= limit }
            // fell asleep: first minute after which 15 of the next 20 are calm; woke up: mirror of that
            var start: Int? = nil, end: Int? = nil
            if asleep.count > 20 {
                for i in 0..<(asleep.count - 20) where asleep[i] {
                    if asleep[i..<(i + 20)].filter({ $0 }).count >= 15 { start = i; break }
                }
                for i in stride(from: asleep.count - 1, through: 20, by: -1) where asleep[i] {
                    if asleep[(i - 19)...i].filter({ $0 }).count >= 15 { end = i; break }
                }
            }
            if let a = start, let b = end, b > a + 30 {
                let inside = Array(asleep[a...b])
                d.sleepStart = a
                d.sleepEnd = b
                d.sleepMin = Double(inside.filter { $0 }.count)
                var wakes = 0, run = 0
                for v in inside { if v { if run >= 5 { wakes += 1 }; run = 0 } else { run += 1 } }
                d.wakeUps = wakes
                let hrs = night[a...b].filter { $0 > 0 }
                d.sleepHR = hrs.isEmpty ? nil : Double(hrs.reduce(0, +)) / Double(hrs.count)
            } else {
                d.sleepStart = nil; d.sleepEnd = nil; d.wakeUps = nil; d.sleepHR = nil
                d.sleepMin = Double(nightHave.filter { Double($0) <= limit }.count)
            }
        }
    }

    /// Share of the day (so far) with pulse recorded. WHOOP, for example, passes pulse to «Здоровье» only during activities.
    func hrCoverage(_ day: Date) -> Double {
        guard let d = hrDay(day) else { return 0 }
        let start = Calendar.current.startOfDay(for: day)
        let elapsed = Calendar.current.isDateInToday(day) ? min(1440, max(60, Date().timeIntervalSince(start) / 60)) : 1440
        return min(1, d.n / elapsed)
    }

    /// Active calories the watch/ring counted, else our estimate from pulse.
    func dayActiveKcal(_ day: Date) -> (kcal: Double, fromWatch: Bool)? {
        let d = hrDay(day)
        if d?.hkWatch != false, let a = d?.hkKcal ?? db.activeKcal?[Store.activeDayKey(day)], a > 0 { return (a, true) }
        if let d, d.kcal > 0, d.n >= 60 { return (d.kcal, false) }
        return nil
    }

    /// Day strain 0–100. From raised pulse when the band was worn most of the day;
    /// when pulse is patchy, also from the active calories the watch counted (activities, workouts).
    func strain(_ day: Date) -> Double? {
        let d = hrDay(day)
        var fromHR: Double? = nil
        if let d, d.n >= 20 { fromHR = BodyMath.strain(trimp: d.trimp) }
        var fromKcal: Double? = nil
        if hrCoverage(day) < 0.5, let k = dayActiveKcal(day), k.fromWatch { fromKcal = 100 * (1 - exp(-k.kcal / 750)) }
        let v = [fromHR, fromKcal].compactMap { $0 }.max()
        return v.map { $0.rounded() }
    }

    /// Where today's load should land for this recovery.
    func strainTarget(_ recovery: Double) -> ClosedRange<Int> { recovery >= 67 ? 45...75 : (recovery >= 34 ? 25...50 : 5...25) }

    /// How much sleep this age needs (hours): 13–17 → 9 (range 8–10), adults → 8 (range 7–9).
    var sleepNeedHours: Double { age < 13 ? 10 : (age < 18 ? 9 : 8) }

    /// Values of the 30 nights before `day`.
    func past(_ day: Date, days: Int = 30, _ value: (HRDay) -> Double?) -> [Double] {
        let key = Store.hrDayKey(day), from = Store.hrDayKey(day.adding(days: -days))
        return (db.hr ?? [:]).filter { $0.key < key && $0.key >= from }.compactMap { value($0.value) }
    }

    func hrvBase(_ day: Date) -> BodyMath.Base? {
        guard let d = hrDay(day), d.hrv != nil else { return nil }
        let kind = d.hrvKind
        return BodyMath.base(past(day) { $0.hrvKind == kind ? $0.hrv : nil })
    }

    /// Recovery 1–99: tonight's resting pulse, HRV, breathing and sleep against the person's own last 30 nights.
    func recovery(_ day: Date) -> Double? {
        guard let d = hrDay(day), let rest = d.nightRest else { return nil }
        return BodyMath.recovery(rest: rest, restBase: BodyMath.base(past(day) { $0.nightRest }), hrv: d.hrv, hrvBase: hrvBase(day),
                                 resp: d.resp, respBase: BodyMath.base(past(day) { $0.resp }), sleepMin: d.sleepMin, needMin: sleepNeedHours * 60)
    }

    /// The three things that moved recovery most, in plain words. `good` nil = as usual.
    func recoveryWhy(_ day: Date) -> [(text: String, good: Bool?)] {
        guard let d = hrDay(day) else { return [] }
        var out: [(String, Bool?)] = []
        if let r = d.nightRest, let b = BodyMath.base(past(day) { $0.nightRest }), b.n >= BodyMath.nightsNeeded {
            let x = r - b.mean
            out.append((abs(x) < 1.5 ? LF("Пульс покоя {0}: как обычно", fmt(r)) : LF("Пульс покоя {0}: {1} к обычному", fmt(r), (x > 0 ? "+" : "−") + fmt(abs(x))), abs(x) < 1.5 ? nil : x < 0))
        }
        if let h = d.hrv, let b = hrvBase(day), b.n >= BodyMath.nightsNeeded, b.mean > 0 {
            let x = (h / b.mean - 1) * 100
            out.append((abs(x) < 5 ? LF("Вариабельность {0} мс: как обычно", fmt(h)) : LF("Вариабельность {0} мс: {1}%", fmt(h), (x > 0 ? "+" : "−") + fmt(abs(x))), abs(x) < 5 ? nil : x > 0))
        }
        if let m = d.sleepMin {
            let q = m / (sleepNeedHours * 60)
            out.append((LF("Сон {0} из {1} ч", PulseUI.hours(m), fmt(sleepNeedHours)), q >= 0.9 ? true : (q >= 0.8 ? nil : false)))
        }
        return out
    }

    var recoveryNightsLeft: Int {
        max(0, 4 - (db.hr ?? [:]).values.filter { $0.nightRest != nil }.count)
    }

    /// Clock time for a sleep offset (minutes after 21:00).
    static func sleepClock(_ offset: Int) -> String {
        let m = (((21 * 60 + offset) % 1440) + 1440) % 1440
        return String(format: "%d:%02d", m / 60, m % 60)
    }

    /// "Body age": your real age shifted by how your resting pulse (and HRV trend) compares with typical values.
    var fitnessAge: Double? {
        let nights = (db.hr ?? [:]).values.compactMap { $0.hkRest ?? $0.nightRest }
        guard nights.count >= 3 else { return nil }
        let rest = nights.sorted()[nights.count / 2]
        // typical night resting pulse; teenagers' is a few beats higher than adults'
        let typical: Double = (db.profile.sex == .male ? 62 : 65) + (age < 18 ? 3 : 0)
        let shift = max(age < 18 ? -4 : -12, min(15, (rest - typical) * 0.4))
        return max(10, (Double(age) + shift).rounded())
    }

    var hasPulseData: Bool { !(db.hr ?? [:]).isEmpty }

    /// Active calories from pulse, used instead of steps when the band was worn long enough.
    func hrActiveKcal(on day: Date) -> Double? {
        guard let d = hrDay(day), d.n >= 120 else { return nil }
        return d.kcal
    }
}

// MARK: - Bluetooth

final class PulseManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = PulseManager()

    enum Status: Equatable { case idle, off, denied, scanning, connecting, connected, noPulse }
    struct Found: Identifiable, Equatable { let id: UUID; var name: String; var hasHR: Bool; var rssi: Int }

    @Published var status: Status = .idle
    @Published var bpm: Int = 0
    @Published var battery: Int? = nil
    @Published var found: [Found] = []
    @Published var deviceName: String = UserDefaults.standard.string(forKey: "flante.pulse.name") ?? ""
    @Published var lastBeat: Date? = nil

    weak var store: Store?
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var seen: [UUID: CBPeripheral] = [:]
    private let hrService = CBUUID(string: "180D"), hrChar = CBUUID(string: "2A37")
    private let batService = CBUUID(string: "180F"), batChar = CBUUID(string: "2A19")

    private var minuteKey = -1, sum = 0, count = 0, minuteDate = Date()
    private var rr: [Double] = []

    var savedID: UUID? {
        get { UserDefaults.standard.string(forKey: "flante.pulse.id").flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "flante.pulse.id") }
    }

    /// Call once at launch: reconnects to the saved band (asks for Bluetooth only if a band was added before).
    func start(store: Store) {
        self.store = store
        store.upgradeHR()
        if savedID != nil { ensureCentral() }
    }

    private func ensureCentral() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main,
                                       options: [CBCentralManagerOptionRestoreIdentifierKey: "flante.pulse"])
        }
    }

    func scan() {
        ensureCentral()
        found = []
        seen = [:]
        guard let c = central, c.state == .poweredOn else { return }
        status = .scanning
        c.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, self.status == .scanning else { return }
            self.central?.stopScan()
            self.status = .idle
        }
    }

    func connect(_ f: Found) {
        guard let c = central, let p = seen[f.id] else { return }
        c.stopScan()
        savedID = f.id
        deviceName = f.name
        UserDefaults.standard.set(f.name, forKey: "flante.pulse.name")
        attach(p)
    }

    func forget() {
        if let p = peripheral { central?.cancelPeripheralConnection(p) }
        peripheral = nil
        savedID = nil
        deviceName = ""
        UserDefaults.standard.removeObject(forKey: "flante.pulse.name")
        bpm = 0
        battery = nil
        status = .idle
    }

    private func attach(_ p: CBPeripheral) {
        peripheral = p
        p.delegate = self
        status = .connecting
        central?.connect(p, options: nil)       // no timeout: connects whenever the band comes in range
    }

    private func reconnectSaved() {
        guard let c = central, c.state == .poweredOn, let id = savedID, status != .connected else { return }
        if let p = c.retrievePeripherals(withIdentifiers: [id]).first { attach(p) }
    }

    // MARK: Central

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if savedID != nil { reconnectSaved() } else if status == .idle || status == .off { status = .idle }
        case .unauthorized: status = .denied
        case .poweredOff, .unsupported: status = .off
        default: break
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let ps = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral], let p = ps.first {
            peripheral = p
            p.delegate = self
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let hasHR = services.contains(hrService)
        let name = p.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard hasHR || !name.isEmpty else { return }
        seen[p.identifier] = p
        let f = Found(id: p.identifier, name: name.isEmpty ? L("Пульсометр") : name, hasHR: hasHR, rssi: RSSI.intValue)
        if let i = found.firstIndex(where: { $0.id == f.id }) { found[i] = f } else { found.append(f) }
        found.sort { ($0.hasHR ? 1 : 0, $0.rssi) > ($1.hasHR ? 1 : 0, $1.rssi) }
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        p.discoverServices([hrService, batService])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        status = .idle
        reconnectSaved()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        flushMinute()
        bpm = 0
        if savedID != nil { attach(p) } else { status = .idle }
    }

    // MARK: Peripheral

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        let list = p.services ?? []
        guard list.contains(where: { $0.uuid == hrService }) else {
            status = .noPulse
            central?.cancelPeripheralConnection(p)
            savedID = nil
            return
        }
        for s in list {
            p.discoverCharacteristics(s.uuid == hrService ? [hrChar] : [batChar], for: s)
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] {
            if c.uuid == hrChar { p.setNotifyValue(true, for: c); status = .connected }
            if c.uuid == batChar { p.readValue(for: c); p.setNotifyValue(true, for: c) }
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let data = c.value, !data.isEmpty else { return }
        if c.uuid == batChar { battery = Int(data[0]); return }
        guard c.uuid == hrChar, data.count >= 2 else { return }
        let b = [UInt8](data)
        let flags = b[0]
        var i = 1
        var value = 0
        if flags & 0x01 != 0 {
            guard b.count >= 3 else { return }
            value = Int(b[1]) | Int(b[2]) << 8
            i = 3
        } else {
            value = Int(b[1])
            i = 2
        }
        if flags & 0x08 != 0 { i += 2 }                 // energy expended, not used
        if flags & 0x10 != 0 {
            while i + 1 < b.count {
                let ms = Double(Int(b[i]) | Int(b[i + 1]) << 8) / 1024 * 1000
                if ms > 300, ms < 2000 { rr.append(ms) }
                i += 2
            }
        }
        guard value >= 30, value <= 230 else { return }
        bpm = value
        lastBeat = Date()
        if status != .connected { status = .connected }
        let now = Date()
        let cal = Calendar.current
        let key = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        if key != minuteKey { flushMinute(); minuteKey = key; minuteDate = now }
        sum += value
        count += 1
    }

    private func flushMinute() {
        defer { sum = 0; count = 0; rr = [] }
        guard count > 0, let store else { return }
        var rmssd: Double? = nil
        if rr.count >= 20 {
            var sq = 0.0, n = 0.0
            for j in 1..<rr.count {
                let d = rr[j] - rr[j - 1]
                if abs(d) < rr[j - 1] * 0.2 { sq += d * d; n += 1 }
            }
            if n >= 10 { rmssd = (sq / n).squareRoot() }
        }
        store.addHR(minute: Int((Double(sum) / Double(count)).rounded()), at: minuteDate, rmssd: rmssd)
    }
}

// MARK: - UI

enum PulseUI {
    static func hours(_ min: Double) -> String {
        let m = Int(min.rounded())
        if m < 60 { return LF("{0} мин", "\(m)") }
        return LF("{0} ч {1} мин", "\(m / 60)", "\(m % 60)")
    }
    static func recoveryColor(_ v: Double) -> Color { v >= 67 ? Theme.good : (v >= 34 ? Theme.fat : Theme.bad) }
    static func recoveryText(_ v: Double) -> String {
        v >= 67 ? L("Тело восстановилось. Можно тренироваться в полную силу.")
            : (v >= 34 ? L("Восстановление среднее. Подойдёт умеренная нагрузка.") : L("Тело устало. Сегодня лучше лёгкая тренировка или отдых."))
    }
    static func strainText(_ v: Double) -> String {
        v >= 70 ? L("Очень высокая") : (v >= 45 ? L("Высокая") : (v >= 20 ? L("Умеренная") : L("Лёгкая")))
    }
}

/// Row for the settings screen: the only place where a band is added or removed.
struct PulseSettingsRow: View {
    @ObservedObject var pulse = PulseManager.shared
    @ObservedObject var health = HealthManager.shared
    var onOpen: () -> Void

    private var summary: String {
        var parts: [String] = []
        if health.enabled { parts.append(L("«Здоровье» подключено")) }
        if pulse.savedID != nil {
            let name = pulse.deviceName.isEmpty ? L("Браслет") : pulse.deviceName
            parts.append(pulse.status == .connected ? (pulse.bpm > 0 ? LF("{0}: {1} уд/мин", "\(name)", "\(pulse.bpm)") : LF("{0}: пульс не идёт", "\(name)")) : LF("{0}: нет связи", "\(name)"))
        }
        return parts.isEmpty ? L("Apple Watch, кольца, Garmin, Mi Band и другие") : parts.joined(separator: " · ")
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 14) {
                Image(systemName: "applewatch.radiowaves.left.and.right").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(pulse.savedID != nil || health.enabled ? Theme.onAccent : Theme.accent)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(pulse.savedID != nil || health.enabled ? Theme.accent : Theme.accent.opacity(0.15)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(pulse.savedID != nil || health.enabled ? L("Часы и браслеты") : L("Подключить часы, кольцо или браслет"))
                        .font(F.headline).foregroundStyle(Theme.text)
                    Text(summary).font(F.sub).foregroundStyle(Theme.text2).lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Animated heart with rings, used on the connection screen.
struct PulseHero: View {
    var active: Bool
    var bpm: Int
    @State private var beat = false
    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Circle().stroke(Theme.accent.opacity(active ? 0.28 - Double(i) * 0.08 : 0.08), lineWidth: 1.5)
                    .frame(width: 96 + CGFloat(i) * 44, height: 96 + CGFloat(i) * 44)
                    .scaleEffect(beat && active ? 1.06 : 1)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true).delay(Double(i) * 0.12), value: beat)
            }
            Circle().fill(active ? Theme.accent : Theme.card2).frame(width: 96, height: 96)
            if bpm > 0 {
                VStack(spacing: -2) {
                    Text("\(bpm)").font(F.number(30)).foregroundStyle(Theme.onAccent)
                    Text(L("уд/мин")).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.onAccent.opacity(0.7))
                }
            } else {
                Image(systemName: "heart.fill").font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(active ? Theme.onAccent : Theme.text3)
                    .scaleEffect(beat && active ? 1.12 : 1)
                    .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: beat)
            }
        }
        .frame(height: 200)
        .frame(maxWidth: .infinity)
        .onAppear { beat = true }
    }
}

struct BluetoothSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var pulse = PulseManager.shared

    private var statusText: String {
        switch pulse.status {
        case .connected: return pulse.bpm > 0 ? L("Подключено. Пульс идёт") : L("Подключено, но пульс не идёт — включи на устройстве трансляцию пульса")
        case .connecting: return L("Жду браслет рядом…")
        case .scanning: return L("Ищу устройства поблизости…")
        case .off: return L("Bluetooth выключен. Включи его в настройках телефона")
        case .denied: return L("Нет доступа к Bluetooth. Разреши его для Flante в настройках")
        case .noPulse: return L("Это устройство не отдаёт пульс. Включи на нём трансляцию пульса и попробуй снова")
        case .idle: return pulse.savedID == nil ? L("Часы ещё не подключены") : L("Нет связи с браслетом")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: S.l) {
                    VStack(spacing: 6) {
                        PulseHero(active: pulse.status == .connected || pulse.status == .scanning || pulse.status == .connecting, bpm: pulse.bpm)
                        Text(pulse.savedID != nil && !pulse.deviceName.isEmpty ? pulse.deviceName : L("Часы и браслеты"))
                            .font(F.title).foregroundStyle(Theme.text)
                        Text(statusText).font(F.sub).foregroundStyle(Theme.text2)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        if let b = pulse.battery {
                            Label(LF("Заряд {0}%", "\(b)"), systemImage: "battery.75").font(F.caption).foregroundStyle(Theme.text3).padding(.top, 2)
                        }
                    }
                    if pulse.savedID == nil {
                        PrimaryButton(title: pulse.status == .scanning ? L("Ищу…") : L("Найти устройство"), icon: "magnifyingglass",
                                      enabled: pulse.status != .scanning) { haptic(.medium); pulse.scan() }
                        if !pulse.found.isEmpty { list }
                        steps
                    } else {
                        if pulse.status == .connected {
                            PrimaryButton(title: L("Готово"), icon: "checkmark") { dismiss() }
                        }
                        Button(role: .destructive) { haptic(); pulse.forget() } label: {
                            Text(L("Отключить и забыть устройство")).font(F.sub.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }
                    info
                }
                .padding(.horizontal, S.page).padding(.bottom, S.xl)
            }
            .background(AppBackground())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: S.s) {
            Text(L("Найдено рядом")).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
            VStack(spacing: 0) {
                ForEach(Array(pulse.found.prefix(12).enumerated()), id: \.element.id) { i, f in
                    if i > 0 { RowDivider() }
                    Button { haptic(.medium); pulse.connect(f) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: f.hasHR ? "heart.fill" : "dot.radiowaves.left.and.right")
                                .foregroundStyle(f.hasHR ? Theme.accent : Theme.text3).frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.name).font(F.body.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1)
                                Text(f.hasHR ? L("отдаёт пульс") : L("пульс не объявлен — можно попробовать")).font(F.caption).foregroundStyle(Theme.text3)
                            }
                            Spacer()
                            Text(L("Подключить")).font(F.caption.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Capsule().fill(Theme.accent)).foregroundStyle(Theme.onAccent)
                        }
                        .padding(.horizontal, S.m).padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
        }
    }

    private func step(_ n: Int, _ t: String, _ sub: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(F.number(14)).foregroundStyle(Theme.onAccent)
                .frame(width: 26, height: 26).background(Circle().fill(Theme.accent))
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(F.headline).foregroundStyle(Theme.text)
                Text(sub).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private var steps: some View {
        Card {
            VStack(alignment: .leading, spacing: S.m) {
                step(1, L("Надень устройство"), L("И включи на нём трансляцию пульса, если она выключена."))
                step(2, L("Нажми «Найти устройство»"), L("Держи браслет рядом с телефоном. Устройства с сердечком точно отдают пульс."))
                step(3, L("Выбери своё и подключи"), L("Дальше Flante будет находить его сам. Данные смотри во вкладке «Тело»."))
            }
        }
    }

    private var info: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("Что важно знать")).font(F.headline).foregroundStyle(Theme.text)
                Text(L("Можно подключить и «Здоровье», и устройство по Bluetooth сразу: Flante сложит данные в одну ленту, без двойного счёта."))
                Text(L("Через «Здоровье» данные приходят с задержкой — когда часы синхронизируются с телефоном. По Bluetooth пульс идёт сразу, но только пока телефон рядом и Flante не закрыт полностью."))
                Text(L("Данные хранятся у тебя и на твоём сервере и не удаляются. Сон, восстановление и возраст тела — оценка по пульсу, не медицинское измерение."))
            }
            .font(F.sub).foregroundStyle(Theme.text2)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Compact summary for the Today screen; opens the «Тело» tab.
struct BodySummaryCard: View {
    @EnvironmentObject var store: Store
    var onOpen: () -> Void
    var body: some View {
        let today = Date()
        let d = store.hrDay(today)
        let r = store.recovery(today)
        return Button(action: { haptic(); onOpen() }) {
            Card {
                HStack(spacing: S.m) {
                    ZStack {
                        RingView(progress: (r ?? 0) / 100, colors: [r.map { PulseUI.recoveryColor($0) } ?? Theme.card2], lineWidth: 7)
                        Text(r.map { fmt($0) } ?? "—").font(F.number(17)).foregroundStyle(Theme.text)
                    }
                    .frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("Тело сегодня")).font(F.headline).foregroundStyle(Theme.text)
                        HStack(spacing: 14) {
                            mini("moon.fill", d?.sleepMin.map { PulseUI.hours($0) } ?? "—")
                            mini("bolt.fill", store.strain(today).map { fmt($0) } ?? "—")
                            mini("heart.fill", d.flatMap { $0.rest > 0 ? fmt($0.nightRest ?? $0.rest) : nil } ?? "—")
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                }
            }
        }
        .buttonStyle(PressStyle())
    }

    private func mini(_ icon: String, _ v: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent)
            Text(v).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
        }
    }
}
