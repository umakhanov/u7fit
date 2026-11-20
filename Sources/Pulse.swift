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
    var rmssdSum: Double? = nil     // night HRV accumulator (ms)
    var rmssdN: Double? = nil
    var rmssd: Double? { (rmssdN ?? 0) > 0 ? (rmssdSum ?? 0) / (rmssdN ?? 1) : nil }
}

extension Store {
    private static let hrKey: DateFormatter = {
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
            d.rmssdSum = (d.rmssdSum ?? 0) + rmssd
            d.rmssdN = (d.rmssdN ?? 0) + 1
        }
        let prev = all[Store.hrDayKey(date.adding(days: -1))]?.mins
        recalc(&d, prevMins: prev)
        all[key] = d
        // keep per-minute data for a week, summaries for a year
        let keep = Store.hrDayKey(date.adding(days: -7))
        let drop = Store.hrDayKey(date.adding(days: -365))
        for (k, v) in all where k < keep && v.mins != nil { var x = v; x.mins = nil; all[k] = x }
        for k in all.keys where k < drop { all[k] = nil }
        db.hr = all
    }

    private func recalc(_ d: inout HRDay, prevMins: [Int]?) {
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
        let restPerMin = bmr / 1440
        var zones = [0.0, 0, 0, 0, 0], kcal = 0.0, trimp = 0.0
        for v in have {
            let r = max(0, min(1, (Double(v) - rest) / span))
            if r >= 0.5 { zones[min(4, Int((r - 0.5) * 10))] += 1 }
            trimp += r * (male ? 0.64 * exp(1.92 * r) : 0.86 * exp(1.67 * r))
            if r >= 0.35 {
                let hr = Double(v), w = currentWeight, a = Double(age)
                let gross = male ? (-55.0969 + 0.6309 * hr + 0.1988 * w + 0.2017 * a) / 4.184
                                 : (-20.4022 + 0.4472 * hr - 0.1263 * w + 0.074 * a) / 4.184
                kcal += max(0, gross - restPerMin)
            }
        }
        d.zones = zones
        d.kcal = kcal.rounded()
        d.trimp = trimp
        // night = 21:00 yesterday ... 11:00 today
        var night: [Int] = []
        if let p = prevMins, p.count == 1440 { night += p[1260..<1440] }
        night += mins[0..<660]
        let nightHave = night.filter { $0 > 0 }
        if nightHave.count >= 60, let low = lowest5(night[0...]) {
            d.nightRest = low
            let limit = low + max(6, 0.1 * (hrMax - low))
            d.sleepMin = Double(nightHave.filter { Double($0) <= limit }.count)
        }
    }

    /// Day strain 0–100 from time spent at elevated pulse.
    func strain(_ day: Date) -> Double? {
        guard let d = hrDay(day), d.n >= 20 else { return nil }
        return (100 * (1 - exp(-d.trimp / 150))).rounded()
    }

    /// Recovery 1–99: tonight's resting pulse (and HRV if the band sends it) against your usual, plus sleep length.
    func recovery(_ day: Date) -> Double? {
        guard let d = hrDay(day), let rest = d.nightRest else { return nil }
        let key = Store.hrDayKey(day)
        let past = (db.hr ?? [:]).filter { $0.key < key && $0.value.nightRest != nil }.sorted { $0.key > $1.key }.prefix(14).map { $0.value }
        guard past.count >= 3 else { return nil }
        let base = past.compactMap { $0.nightRest }.reduce(0, +) / Double(past.count)
        var score = 62 + (base - rest) * 5
        let pastHRV = past.compactMap { $0.rmssd }
        if let hrv = d.rmssd, pastHRV.count >= 3 {
            let b = pastHRV.reduce(0, +) / Double(pastHRV.count)
            if b > 0 { score += max(-20, min(20, (hrv / b - 1) * 50)) }
        }
        if let s = d.sleepMin { score += max(-12, min(8, (s / 60 - 7.5) * 4)) }
        return max(1, min(99, score.rounded()))
    }

    var recoveryNightsLeft: Int {
        max(0, 4 - (db.hr ?? [:]).values.filter { $0.nightRest != nil }.count)
    }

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
        let f = Found(id: p.identifier, name: name.isEmpty ? "Пульсометр" : name, hasHR: hasHR, rssi: RSSI.intValue)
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

struct PulseCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var pulse = PulseManager.shared
    var onOpen: () -> Void

    var body: some View {
        let today = Date()
        let d = store.hrDay(today)
        return Button(action: { haptic(); onOpen() }) {
            Card {
                if pulse.savedID == nil && d == nil {
                    HStack(spacing: 14) {
                        Image(systemName: "heart.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.onAccent)
                            .frame(width: 44, height: 44).background(Circle().fill(Theme.accent))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Подключить браслет").font(F.headline).foregroundStyle(Theme.text)
                            Text("Пульс по Bluetooth: нагрузка, сон, восстановление").font(F.sub).foregroundStyle(Theme.text2)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                    }
                } else {
                    VStack(alignment: .leading, spacing: S.m) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Пульс").font(F.sub).foregroundStyle(Theme.text2)
                            Spacer()
                            HStack(spacing: 5) {
                                Circle().fill(pulse.status == .connected ? Theme.good : Theme.text3).frame(width: 7, height: 7)
                                Text(pulse.status == .connected ? "на связи" : "нет связи").font(F.caption).foregroundStyle(Theme.text3)
                            }
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(pulse.bpm > 0 ? "\(pulse.bpm)" : "—").font(F.number(40)).foregroundStyle(Theme.text)
                            Text("уд/мин").font(F.sub).foregroundStyle(Theme.text2)
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                        }
                        HStack(spacing: 0) {
                            tile("Нагрузка", store.strain(today).map { fmt($0) } ?? "—")
                            tile("Восстановление", store.recovery(today).map { "\(fmt($0))%" } ?? "—")
                            tile("Сон", d?.sleepMin.map { PulseSheet.hours($0) } ?? "—")
                        }
                    }
                }
            }
        }
        .buttonStyle(PressStyle())
    }

    private func tile(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(F.caption).foregroundStyle(Theme.text2)
            Text(v).font(F.number(17)).foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PulseSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var pulse = PulseManager.shared

    static func hours(_ min: Double) -> String {
        let m = Int(min.rounded())
        return "\(m / 60) ч \(m % 60) мин"
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    device
                    if let d = store.hrDay(Date()), d.n > 0 { today(d) }
                    if pulse.savedID == nil { search }
                    help
                }
                .padding(.horizontal, S.page).padding(.top, S.s).padding(.bottom, S.xl)
            }
            .background(AppBackground())
            .navigationTitle("Браслет")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }

    private var statusText: String {
        switch pulse.status {
        case .connected: return "Подключён, пульс идёт"
        case .connecting: return "Ищу браслет рядом…"
        case .scanning: return "Поиск устройств…"
        case .off: return "Bluetooth выключен — включи его в настройках"
        case .denied: return "Нет доступа к Bluetooth — разреши его для Flante в настройках"
        case .noPulse: return "Это устройство не отдаёт пульс. Включи на нём трансляцию пульса и попробуй снова"
        case .idle: return pulse.savedID == nil ? "Не подключён" : "Нет связи"
        }
    }

    private var device: some View {
        Card {
            VStack(alignment: .leading, spacing: S.m) {
                HStack(spacing: 14) {
                    Image(systemName: "heart.fill").font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(pulse.status == .connected ? Theme.onAccent : Theme.text2)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(pulse.status == .connected ? Theme.accent : Theme.card2))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pulse.deviceName.isEmpty ? "Браслет" : pulse.deviceName).font(F.headline).foregroundStyle(Theme.text)
                        Text(statusText).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if pulse.bpm > 0 {
                        Text("\(pulse.bpm)").font(F.number(28)).foregroundStyle(Theme.text)
                    }
                }
                if let b = pulse.battery {
                    Text("Заряд браслета: \(b)%").font(F.caption).foregroundStyle(Theme.text3)
                }
                if pulse.savedID != nil {
                    Button(role: .destructive) { pulse.forget() } label: {
                        Text("Отключить и забыть").font(F.sub.weight(.semibold))
                    }
                }
            }
        }
    }

    private func today(_ d: HRDay) -> some View {
        let names = ["Лёгкая", "Жиросжигание", "Аэробная", "Тяжёлая", "Максимум"]
        let total = max(d.zones.reduce(0, +), 1)
        return VStack(alignment: .leading, spacing: S.s) {
            Text("Сегодня").font(F.title).foregroundStyle(Theme.text)
            Card {
                VStack(alignment: .leading, spacing: S.m) {
                    HStack(spacing: 0) {
                        cell("Нагрузка", store.strain(Date()).map { "\(fmt($0)) из 100" } ?? "—")
                        cell("Сожжено", "\(fmt(d.kcal)) ккал")
                    }
                    HStack(spacing: 0) {
                        cell("Восстановление", store.recovery(Date()).map { "\(fmt($0))%" } ?? "—")
                        cell("Сон (примерно)", d.sleepMin.map { PulseSheet.hours($0) } ?? "—")
                    }
                    HStack(spacing: 0) {
                        cell("Пульс покоя", d.rest > 0 ? fmt(d.nightRest ?? d.rest) : "—")
                        cell("Средний / макс", "\(fmt(d.avg)) / \(fmt(d.peak))")
                    }
                    if store.recovery(Date()) == nil {
                        Text(store.recoveryNightsLeft > 0
                             ? "Восстановление появится, когда браслет отходит с тобой ещё \(store.recoveryNightsLeft) ноч. — нужно узнать твой обычный пульс покоя."
                             : "Чтобы посчитать восстановление за сегодня, нужна запись пульса ночью: телефон рядом, приложение не закрыто.")
                            .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Зоны пульса").font(F.headline).foregroundStyle(Theme.text)
                    ForEach(0..<5, id: \.self) { i in
                        HStack(spacing: 10) {
                            Text(names[i]).font(F.caption).foregroundStyle(Theme.text2).frame(width: 104, alignment: .leading)
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Theme.card2)
                                    Capsule().fill(Theme.accent.opacity(0.35 + 0.16 * Double(i)))
                                        .frame(width: max(4, g.size.width * CGFloat(d.zones[i] / total)))
                                }
                            }
                            .frame(height: 8)
                            Text("\(fmt(d.zones[i])) мин").font(F.caption).foregroundStyle(Theme.text3).frame(width: 58, alignment: .trailing)
                        }
                    }
                }
            }
        }
    }

    private func cell(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(F.caption).foregroundStyle(Theme.text2)
            Text(v).font(F.number(17)).foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: S.s) {
            PrimaryButton(title: pulse.status == .scanning ? "Ищу…" : "Найти браслет", enabled: pulse.status != .scanning) { pulse.scan() }
            if !pulse.found.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(pulse.found.prefix(12).enumerated()), id: \.element.id) { i, f in
                        if i > 0 { RowDivider() }
                        Button { haptic(.medium); pulse.connect(f) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: f.hasHR ? "heart.fill" : "dot.radiowaves.left.and.right")
                                    .foregroundStyle(f.hasHR ? Theme.accent : Theme.text3).frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.name).font(F.body.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1)
                                    Text(f.hasHR ? "отдаёт пульс" : "пульс не объявлен — можно попробовать").font(F.caption).foregroundStyle(Theme.text3)
                                }
                                Spacer()
                                Text("Подключить").font(F.caption.weight(.semibold)).foregroundStyle(Theme.accent)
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
    }

    private var help: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("Как это работает").font(F.headline).foregroundStyle(Theme.text)
                Text("Подходит любой браслет, часы или нагрудный датчик, который отдаёт пульс по Bluetooth. На браслете должна быть включена трансляция пульса.")
                Text("Пульс записывается, пока телефон рядом и Flante не закрыт полностью (свернуть можно). Данные хранятся у тебя и на твоём сервере и не удаляются.")
                Text("Нагрузку, калории, сон и восстановление считает Flante по пульсу. Сон и восстановление — оценка, а не медицинское измерение.")
            }
            .font(F.sub).foregroundStyle(Theme.text2)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
