import SwiftUI
import Charts

// More detail on the «Тело» tab, in the spirit of the WHOOP app, from what watches and rings
// put into Apple Health (WHOOP writes sleep / awake, resting pulse, breathing, blood oxygen,
// workouts; Apple Watch also HRV, wrist temperature, VO₂ max). Nothing is invented: a metric
// with no data shows «нет данных» instead of a guess.

// MARK: - Calculations

extension Store {
    /// Sleep against what this age needs, 0–100.
    func sleepPerformance(_ d: HRDay?) -> Double? {
        guard let m = d?.sleepMin, m > 0 else { return nil }
        return min(100, (m / (sleepNeedHours * 60) * 100).rounded())
    }

    /// Mean and spread of a night value over the 30 days before `day`.
    func baseline(_ value: (HRDay) -> Double?, before day: Date, days: Int = 30) -> (mean: Double, sd: Double, n: Int)? {
        let key = Store.hrDayKey(day), from = Store.hrDayKey(day.adding(days: -days))
        let vals = (db.hr ?? [:]).filter { $0.key < key && $0.key >= from }.compactMap { value($0.value) }
        guard !vals.isEmpty else { return nil }
        let mean = vals.reduce(0, +) / Double(vals.count)
        let sd = (vals.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(vals.count)).squareRoot()
        return (mean, sd, vals.count)
    }

    /// How regular bed and wake times were over the last 4 nights, 0–100.
    func sleepConsistency(_ day: Date) -> Double? {
        let nights = (0..<4).compactMap { hrDay(day.adding(days: -$0)) }.filter { $0.sleepStart != nil && $0.sleepEnd != nil }
        guard nights.count >= 3 else { return nil }
        func sd(_ v: [Double]) -> Double {
            let m = v.reduce(0, +) / Double(v.count)
            return (v.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(v.count)).squareRoot()
        }
        let s = (sd(nights.map { Double($0.sleepStart!) }) + sd(nights.map { Double($0.sleepEnd!) })) / 2
        return max(0, min(100, (100 - s / 1.2).rounded()))     // ±1 h scatter ≈ 50 %
    }

    /// Minutes of sleep missing over the last 7 nights.
    func sleepDebt(_ day: Date) -> Double {
        (0..<7).compactMap { hrDay(day.adding(days: -$0))?.sleepMin }.reduce(0) { $0 + max(0, sleepNeedHours * 60 - $1) }
    }

    /// Stress 0–3 in 15-minute steps from pulse above resting, outside workouts.
    /// Only when the band recorded most of the day: with patchy pulse it would be a guess.
    func stressSeries(_ day: Date) -> [(min: Int, v: Double)]? {
        guard let d = hrDay(day), let mins = d.mins, mins.count == 1440 else { return nil }
        // the daytime (8:00–22:00) must be mostly recorded: WHOOP via Apple Health gives pulse only in sleep and workouts
        let cal = Calendar.current
        let nowMin = cal.isDateInToday(day) ? cal.component(.hour, from: Date()) * 60 + cal.component(.minute, from: Date()) : 1440
        let hi = min(1320, nowMin)
        guard hi - 480 >= 120, Double(mins[480..<hi].filter { $0 > 0 }.count) >= 0.4 * Double(hi - 480) else { return nil }
        let rest = d.hkRest ?? d.nightRest ?? hrBaseline
        let span = max(20, 0.4 * (hrMax - rest))
        let start = Calendar.current.startOfDay(for: day)
        let busy: [ClosedRange<Int>] = (d.acts ?? []).map {
            let a = Int($0.start.timeIntervalSince(start) / 60)
            return max(0, a)...max(0, min(1439, a + Int($0.min)))
        }
        var out: [(Int, Double)] = []
        for b in stride(from: 0, to: 1440, by: 15) {
            if busy.contains(where: { $0.overlaps(b...(b + 14)) }) { continue }
            let v = mins[b..<min(1440, b + 15)].filter { $0 > 0 }
            guard v.count >= 5 else { continue }
            let hr = Double(v.reduce(0, +)) / Double(v.count)
            out.append((b, max(0, min(3, (hr - rest) / span * 3))))
        }
        return out.count >= 8 ? out : nil
    }
}

enum HealthRange {
    case within, out, calibrating(Int), none

    /// A value against the personal range: mean ± max(2 SD, a floor), WHOOP-style. Needs 4 nights first.
    static func check(_ v: Double?, _ b: (mean: Double, sd: Double, n: Int)?, floor: Double) -> HealthRange {
        guard let v else { return .none }
        guard let b, b.n >= 4 else { return .calibrating(b?.n ?? 0) }
        return abs(v - b.mean) <= max(2 * b.sd, floor) ? .within : .out
    }
}

// MARK: - Day switcher and calendar

struct BodyDayBar: View {
    @Binding var day: Date
    @State private var showCal = false
    var body: some View {
        let today = Calendar.current.isDateInToday(day)
        HStack(spacing: 10) {
            Button { haptic(); day = day.adding(days: -1) } label: {
                Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold)).frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.card))
            }
            Button { haptic(); showCal = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar").font(.system(size: 13, weight: .semibold))
                    Text(today ? L("Сегодня") : DF.dayTitle(day)).font(F.sub.weight(.semibold))
                }
                .padding(.horizontal, 14).frame(height: 36)
                .background(Capsule().fill(Theme.card))
            }
            Button { haptic(); day = day.adding(days: 1) } label: {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.card))
            }
            .disabled(today).opacity(today ? 0.35 : 1)
            Spacer(minLength: 0)
            if !today {
                Button(L("К сегодня")) { haptic(); day = Date() }.font(F.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.text)
        .sheet(isPresented: $showCal) { RecoveryCalendar(day: $day) }
    }
}

/// Month grid, each day coloured by recovery: red under 34 %, yellow 34–66 %, green above.
struct RecoveryCalendar: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @Binding var day: Date
    @State private var month = Date()

    var body: some View {
        let cal = Calendar.current
        let first = cal.date(from: cal.dateComponents([.year, .month], from: month)) ?? month
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let f = DateFormatter()
        f.locale = Locale(identifier: Lang.isRu ? "ru_RU" : "en_US")
        f.dateFormat = "LLLL yyyy"
        let syms = Array(f.veryShortStandaloneWeekdaySymbols[(cal.firstWeekday - 1)...] + f.veryShortStandaloneWeekdaySymbols[..<(cal.firstWeekday - 1)])
        return NavigationStack {
            VStack(spacing: S.m) {
                HStack {
                    Button { month = month.adding(months: -1) } label: { Image(systemName: "chevron.left").frame(width: 40, height: 40) }
                    Spacer()
                    Text(f.string(from: first).capitalized).font(F.headline).foregroundStyle(Theme.text)
                    Spacer()
                    Button { month = month.adding(months: 1) } label: { Image(systemName: "chevron.right").frame(width: 40, height: 40) }
                        .disabled(cal.isDate(first, equalTo: Date(), toGranularity: .month))
                }
                .foregroundStyle(Theme.text)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 10) {
                    ForEach(Array(syms.enumerated()), id: \.offset) { _, s in
                        Text(s.uppercased()).font(F.caption).foregroundStyle(Theme.text3)
                    }
                    ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 40) }
                    ForEach(1...count, id: \.self) { n in
                        let d = cal.date(byAdding: .day, value: n - 1, to: first) ?? first
                        let r = store.recovery(d)
                        let future = d > Date()
                        Button {
                            guard !future else { return }
                            haptic(); day = d; dismiss()
                        } label: {
                            Text("\(n)").font(F.number(16))
                                .foregroundStyle(future ? Theme.text3 : (r.map { PulseUI.recoveryColor($0) } ?? Theme.text))
                                .frame(width: 40, height: 40)
                                .background(Circle().stroke(cal.isDate(d, inSameDayAs: day) ? Theme.text : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 14) {
                    legend(Theme.bad, "< 34%"); legend(Theme.fat, "34–66%"); legend(Theme.good, "> 66%")
                }
                Spacer()
            }
            .padding(S.page)
            .background(AppBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
            .onAppear { month = day }
        }
        .presentationDetents([.medium, .large])
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { Circle().fill(c).frame(width: 8, height: 8); Text(t).font(F.caption).foregroundStyle(Theme.text2) }
    }
}

extension Date {
    func adding(months: Int) -> Date { Calendar.current.date(byAdding: .month, value: months, to: self) ?? self }
}

// MARK: - Sleep in detail

struct SleepDetailSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let day: Date

    var body: some View {
        let d = store.hrDay(day)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    if let d, let m = d.sleepMin {
                        header(d, m)
                        if let a = d.sleepStart, let b = d.sleepEnd, b > a { timeline(d, a, b) }
                        stages(d, m)
                        numbers(d, m)
                        if let hr = nightPulse(d) { pulseChart(hr) }
                        Text(L("Норма сна: 8–10 часов в 13–17 лет, 7–9 часов у взрослых. Эффективность — доля времени в постели, когда ты спал. Стабильность — насколько одинаково ты ложился и вставал последние 4 ночи."))
                            .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(L("За эту ночь нет данных о сне.")).font(F.sub).foregroundStyle(Theme.text2)
                    }
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .navigationTitle(L("Сон"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private func header(_ d: HRDay, _ m: Double) -> some View {
        let perf = store.sleepPerformance(d) ?? 0
        return Card {
            HStack(spacing: S.l) {
                ZStack {
                    RingView(progress: perf / 100, colors: [perf >= 85 ? Theme.good : (perf >= 70 ? Theme.fat : Theme.bad)], lineWidth: 11)
                    VStack(spacing: -2) {
                        Text("\(Int(perf))").font(F.number(30)).foregroundStyle(Theme.text)
                        Text("%").font(F.caption).foregroundStyle(Theme.text2)
                    }
                }
                .frame(width: 100, height: 100)
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Качество сна")).font(F.headline).foregroundStyle(Theme.text)
                    Text(LF("{0} из нужных {1} ч", PulseUI.hours(m), "\(fmt(store.sleepNeedHours))"))
                        .font(F.sub).foregroundStyle(Theme.text2)
                    if let src = d.sleepSrc { Text(LF("Данные: {0}", src)).font(F.caption).foregroundStyle(Theme.text3) }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private static func kindColor(_ k: Int) -> Color {
        switch k {
        case 2: return Theme.fat
        case 3: return Theme.protein.opacity(0.75)
        case 4: return Color(hex: 0xC56BFF)
        case 5: return Color(hex: 0x8E7BFF)
        default: return Theme.protein
        }
    }

    private func timeline(_ d: HRDay, _ a: Int, _ b: Int) -> some View {
        let segs = d.segs ?? [[a, b, 1]]
        let total = CGFloat(b - a)
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Text(L("Ночь по времени")).font(F.headline).foregroundStyle(Theme.text)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6).fill(Theme.card2)
                        ForEach(Array(segs.enumerated()), id: \.offset) { _, s in
                            let x = CGFloat(max(s[0], a) - a) / total * g.size.width
                            let w = max(1, CGFloat(min(s[1], b) - max(s[0], a)) / total * g.size.width)
                            Rectangle().fill(Self.kindColor(s[2])).frame(width: w).offset(x: x)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .frame(height: 34)
                HStack {
                    Text(Store.sleepClock(a)).font(F.caption).foregroundStyle(Theme.text2)
                    Spacer()
                    Text(Store.sleepClock(b)).font(F.caption).foregroundStyle(Theme.text2)
                }
            }
        }
    }

    private func stages(_ d: HRDay, _ m: Double) -> some View {
        let awake = d.awake ?? 0
        let all = max(1, m + awake)
        var rows: [(String, Double, Int)] = [(L("Бодрствование"), awake, 2)]
        if d.deep != nil || d.rem != nil || d.core != nil {
            rows += [(L("Лёгкий"), d.core ?? 0, 3), (L("Глубокий"), d.deep ?? 0, 4), (L("Быстрый (REM)"), d.rem ?? 0, 5)]
            let other = m - (d.core ?? 0) - (d.deep ?? 0) - (d.rem ?? 0)
            if other > 5 { rows.append((L("Сон без стадии"), other, 1)) }
        } else {
            rows.append((L("Сон"), m, 1))
        }
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Стадии")).font(F.headline).foregroundStyle(Theme.text)
                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Circle().fill(Self.kindColor(r.2)).frame(width: 8, height: 8)
                            Text(r.0).font(F.sub).foregroundStyle(Theme.text)
                            Text("\(Int((r.1 / all * 100).rounded()))%").font(F.caption).foregroundStyle(Theme.text3)
                            Spacer()
                            Text(PulseUI.hours(r.1)).font(F.number(15)).foregroundStyle(Theme.text)
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.card2)
                                Capsule().fill(Self.kindColor(r.2)).frame(width: max(4, g.size.width * CGFloat(r.1 / all)))
                            }
                        }
                        .frame(height: 6)
                    }
                }
                if let deep = d.deep, let rem = d.rem {
                    Text(LF("Восстанавливающий сон (глубокий + REM): {0}", PulseUI.hours(deep + rem)))
                        .font(F.caption).foregroundStyle(Theme.text2)
                } else {
                    Text(L("Стадии сна (лёгкий, глубокий, REM) часы передают в «Здоровье» не всегда: WHOOP, например, отдаёт только «сон» и «бодрствование»."))
                        .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func numbers(_ d: HRDay, _ m: Double) -> some View {
        let inBed = Double((d.sleepEnd ?? 0) - (d.sleepStart ?? 0))
        let debt = store.sleepDebt(day)
        let items: [(String, String)] = [
            (L("В постели"), inBed > 0 ? PulseUI.hours(inBed) : "—"),
            (L("Эффективность"), inBed > 0 ? "\(Int(min(100, m / inBed * 100).rounded()))%" : "—"),
            (L("Стабильность"), store.sleepConsistency(day).map { "\(Int($0))%" } ?? "—"),
            (L("Пробуждения"), d.wakeUps.map { "\($0)" } ?? "—"),
            (L("Пульс во сне"), d.sleepHR.map { fmt($0) } ?? "—"),
            (L("Дыхание"), d.resp.map { LF("{0} вд/мин", fmt($0, 1)) } ?? "—"),
            (L("Недосып за 7 ночей"), debt > 0 ? PulseUI.hours(debt) : L("нет")),
            (L("Норма"), LF("{0} ч", "\(fmt(store.sleepNeedHours))"))
        ]
        return Card {
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 14) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(it.0).font(F.caption).foregroundStyle(Theme.text2)
                        Text(it.1).font(F.number(17)).foregroundStyle(Theme.text)
                    }
                }
            }
        }
    }

    private func nightPulse(_ d: HRDay) -> [(Int, Int)]? {
        guard let a = d.sleepStart, let b = d.sleepEnd, b > a, a < 840 else { return nil }
        var night: [Int] = []
        if let p = store.hrDay(day.adding(days: -1))?.mins, p.count == 1440 { night += p[1260..<1440] } else { night += Array(repeating: 0, count: 180) }
        night += (d.mins?.count == 1440 ? Array(d.mins![0..<660]) : Array(repeating: 0, count: 660))
        let pts = (max(0, a)...min(night.count - 1, b)).compactMap { i in night[i] > 0 ? (i, night[i]) : nil }
        return pts.count >= 30 ? pts : nil
    }

    private func pulseChart(_ pts: [(Int, Int)]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text(L("Пульс за ночь")).font(F.headline).foregroundStyle(Theme.text)
                Chart(Array(pts.enumerated()), id: \.offset) { _, p in
                    LineMark(x: .value("t", p.0), y: .value("bpm", p.1)).foregroundStyle(Theme.bad).interpolationMethod(.catmullRom)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { v in
                        AxisValueLabel { if let i = v.as(Int.self) { Text(Store.sleepClock(i)).font(F.caption) } }
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 140)
            }
        }
    }
}

// MARK: - Health monitor

struct HealthMonitorCard: View {
    @EnvironmentObject var store: Store
    let day: Date

    var body: some View {
        let d = store.hrDay(day)
        let rows: [(String, String, String?, HealthRange, String)] = [
            (L("Дыхание"), "lungs.fill", d?.resp.map { LF("{0} вд/мин", fmt($0, 1)) },
             HealthRange.check(d?.resp, store.baseline({ $0.resp }, before: day), floor: 1), "RESP"),
            (L("Кислород"), "drop.fill", d?.spo2.map { "\(fmt($0))%" },
             HealthRange.check(d?.spo2, store.baseline({ $0.spo2 }, before: day), floor: 2), "SpO₂"),
            (L("Пульс покоя"), "heart.fill", (d?.hkRest ?? d?.nightRest).map { LF("{0} уд/мин", fmt($0)) },
             HealthRange.check(d?.hkRest ?? d?.nightRest, store.baseline({ $0.hkRest ?? $0.nightRest }, before: day), floor: 4), "RHR"),
            (L("Вариабельность"), "waveform.path.ecg", d?.hrv.map { LF("{0} мс", fmt($0)) },
             HealthRange.check(d?.hrv, store.baseline({ $0.hrv }, before: day), floor: 8), "HRV"),
            (L("Температура"), "thermometer.medium", d?.temp.map { "\(fmt($0, 1)) °C" },
             HealthRange.check(d?.temp, store.baseline({ $0.temp }, before: day), floor: 0.5), "TEMP")
        ]
        let have = rows.filter { if case .none = $0.3 { return false }; return true }
        let ok = rows.filter { if case .within = $0.3 { return true }; return false }.count
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(L("Монитор здоровья"), systemImage: "cross.case.fill").font(F.headline).foregroundStyle(Theme.text)
                    Spacer()
                    if !have.isEmpty { Text(LF("{0}/{1} в норме", "\(ok)", "\(have.count)")).font(F.caption.weight(.bold)).foregroundStyle(ok == have.count ? Theme.good : Theme.fat) }
                }
                HStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                        VStack(spacing: 6) {
                            Image(systemName: r.1).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text2)
                            Text(r.4).font(.system(size: 10, weight: .heavy)).foregroundStyle(Theme.text3)
                            status(r.3)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    if i > 0 { RowDivider() }
                    HStack {
                        Text(r.0).font(F.sub).foregroundStyle(Theme.text)
                        Spacer()
                        Text(r.2 ?? L("нет данных")).font(r.2 == nil ? F.caption : F.number(16)).foregroundStyle(r.2 == nil ? Theme.text3 : Theme.text)
                        rangeText(r.3)
                    }
                }
                Text(L("Норма — твой обычный диапазон за последние 30 ночей. Первые 4 ночи идёт калибровка. Если показатель вышел за диапазон, это повод отдохнуть и понаблюдать, а не диагноз."))
                    .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func status(_ r: HealthRange) -> some View {
        switch r {
        case .within: Image(systemName: "checkmark.square.fill").foregroundStyle(Theme.good)
        case .out: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.fat)
        case .calibrating: Image(systemName: "hourglass").foregroundStyle(Theme.text3)
        case .none: Image(systemName: "minus.square").foregroundStyle(Theme.text3.opacity(0.6))
        }
    }

    @ViewBuilder private func rangeText(_ r: HealthRange) -> some View {
        switch r {
        case .within: Text(L("норма")).font(F.caption.weight(.semibold)).foregroundStyle(Theme.good).frame(width: 74, alignment: .trailing)
        case .out: Text(L("вне нормы")).font(F.caption.weight(.semibold)).foregroundStyle(Theme.fat).frame(width: 74, alignment: .trailing)
        case .calibrating(let n): Text(LF("калибр. {0}/4", "\(n)")).font(F.caption).foregroundStyle(Theme.text3).frame(width: 74, alignment: .trailing)
        case .none: Color.clear.frame(width: 74, height: 1)
        }
    }
}

// MARK: - Stress

struct StressCard: View {
    @EnvironmentObject var store: Store
    let day: Date
    var body: some View {
        if let s = store.stressSeries(day) {
            let low = s.filter { $0.v < 1 }.count * 15, mid = s.filter { $0.v >= 1 && $0.v < 2 }.count * 15, high = s.filter { $0.v >= 2 }.count * 15
            let last = s.last?.v ?? 0
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Label(L("Стресс"), systemImage: "gauge.with.needle").font(F.headline).foregroundStyle(Theme.text)
                        Spacer()
                        Text(fmt(last, 1)).font(F.number(22)).foregroundStyle(Self.color(last))
                        Text(last >= 2 ? L("высокий") : (last >= 1 ? L("средний") : L("низкий"))).font(F.caption.weight(.bold)).foregroundStyle(Self.color(last))
                    }
                    Chart(Array(s.enumerated()), id: \.offset) { _, p in
                        BarMark(x: .value("t", p.min), y: .value("s", p.v), width: 3).foregroundStyle(Self.color(p.v))
                    }
                    .chartYScale(domain: 0...3)
                    .chartXScale(domain: 0...1440)
                    .chartXAxis {
                        AxisMarks(values: [0, 360, 720, 1080, 1440]) { v in
                            AxisValueLabel { if let i = v.as(Int.self) { Text(String(format: "%d:00", (i / 60) % 24)).font(F.caption) } }
                        }
                    }
                    .frame(height: 110)
                    HStack(spacing: 0) {
                        part(L("низкий"), low, Theme.protein)
                        part(L("средний"), mid, Theme.good)
                        part(L("высокий"), high, Theme.fat)
                    }
                    Text(L("Оценка по пульсу выше твоего пульса покоя, без времени тренировок. Шкала 0–3."))
                        .font(F.caption).foregroundStyle(Theme.text3)
                }
            }
        }
    }
    static func color(_ v: Double) -> Color { v >= 2 ? Theme.fat : (v >= 1 ? Theme.good : Theme.protein) }
    private func part(_ t: String, _ m: Int, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(PulseUI.hours(Double(m))).font(F.number(16)).foregroundStyle(Theme.text)
            HStack(spacing: 4) { Circle().fill(c).frame(width: 7, height: 7); Text(t).font(F.caption).foregroundStyle(Theme.text2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Strain & recovery over a week

struct StrainRecoveryCard: View {
    @EnvironmentObject var store: Store
    let day: Date
    var body: some View {
        let days = (0..<7).reversed().map { day.adding(days: -$0) }
        let f = DateFormatter()
        f.locale = Locale(identifier: Lang.isRu ? "ru_RU" : "en_US")
        f.dateFormat = "EE"
        let pts = days.map { d in (label: f.string(from: d).capitalized, strain: store.strain(d), rec: store.recovery(d)) }
        let recs = pts.compactMap { $0.rec }, strains = pts.compactMap { $0.strain }
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Нагрузка и восстановление")).font(F.headline).foregroundStyle(Theme.text)
                Chart {
                    ForEach(Array(pts.enumerated()), id: \.offset) { _, p in
                        if let s = p.strain {
                            BarMark(x: .value("d", p.label), y: .value("v", s), width: 16)
                                .foregroundStyle(Theme.protein.opacity(0.55)).cornerRadius(4)
                        }
                    }
                    ForEach(Array(pts.enumerated()), id: \.offset) { _, p in
                        if let r = p.rec {
                            LineMark(x: .value("d", p.label), y: .value("v", r), series: .value("k", "rec"))
                                .foregroundStyle(Theme.text2).interpolationMethod(.monotone)
                            PointMark(x: .value("d", p.label), y: .value("v", r)).foregroundStyle(PulseUI.recoveryColor(r)).symbolSize(55)
                        }
                    }
                }
                .chartYScale(domain: 0...100)
                .chartYAxis { AxisMarks(values: [0, 34, 67, 100]) }
                .frame(height: 170)
                HStack(spacing: 14) {
                    HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2).fill(Theme.protein.opacity(0.55)).frame(width: 10, height: 10); Text(L("нагрузка")).font(F.caption).foregroundStyle(Theme.text2) }
                    HStack(spacing: 5) { Circle().fill(Theme.good).frame(width: 9, height: 9); Text(L("восстановление")).font(F.caption).foregroundStyle(Theme.text2) }
                    Spacer()
                }
                HStack(spacing: 0) {
                    avg(L("Ср. восстановление"), recs.isEmpty ? "—" : "\(Int((recs.reduce(0, +) / Double(recs.count)).rounded()))%")
                    avg(L("Ср. нагрузка"), strains.isEmpty ? "—" : fmt(strains.reduce(0, +) / Double(strains.count)))
                }
            }
        }
    }
    private func avg(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(F.caption).foregroundStyle(Theme.text2)
            Text(v).font(F.number(18)).foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Dashboard (value vs your 30-day average)

struct BodyDashboard: View {
    @EnvironmentObject var store: Store
    let day: Date

    private func avg30(_ f: (Date) -> Double?) -> Double? {
        let v = (1...30).compactMap { f(day.adding(days: -$0)) }.filter { $0 > 0 }
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }
    private func week(_ f: (Date) -> Double) -> Double { (0..<7).reduce(0) { $0 + f(day.adding(days: -$1)) } }

    var body: some View {
        let d = store.hrDay(day)
        let cal = Calendar.current
        let strengthMin: Double = week { x in
            let own = store.workouts(on: x).filter { $0.type == .strength }.reduce(0) { $0 + $1.durationMin }
            let watch = (store.hrDay(x)?.acts ?? []).filter { $0.kind == L("Силовая") }.reduce(0) { $0 + $1.min }
            return max(own, watch)
        }
        let dayEnd = cal.startOfDay(for: day.adding(days: 1)), monthAgo = day.adding(days: -30)
        let weightNow: Double? = store.sortedWeights.last(where: { $0.date <= dayEnd })?.kg
        let weightOld: Double? = store.sortedWeights.last(where: { $0.date <= monthAgo })?.kg
        let zones13: Double = week { x in (store.hrDay(x)?.zones ?? []).prefix(3).reduce(0, +) }
        let zones45: Double = week { x in (store.hrDay(x)?.zones ?? []).suffix(2).reduce(0, +) }
        let vo2 = (store.db.hr ?? [:]).filter { $0.key <= Store.hrDayKey(day) && $0.value.vo2 != nil }.max { $0.key < $1.key }?.value.vo2
        let bmr = store.bmr
        let stepsNow: Double = store.steps(on: day)
        let stepsAvg: Double? = avg30 { store.steps(on: $0) }
        let kcalNow: Double? = store.dayActiveKcal(day).map { bmr + $0.kcal }
        let kcalAvg: Double? = avg30 { x in store.dayActiveKcal(x).map { bmr + $0.kcal } }
        let perfNow: Double? = store.sleepPerformance(d)
        let perfAvg: Double? = avg30 { store.sleepPerformance(store.hrDay($0)) }
        let hrvNow: Double? = d?.hrv
        let hrvAvg: Double? = avg30 { store.hrDay($0)?.hrv }
        let rhrNow: Double? = d?.hkRest ?? d?.nightRest
        let rhrAvg: Double? = avg30 { x in let h = store.hrDay(x); return h?.hkRest ?? h?.nightRest }
        var rows: [(String, String, String?, Double?, Double?, Bool)] = []
        rows.append((L("Шаги"), "figure.walk", stepsNow > 0 ? fmt(stepsNow) : nil, stepsNow, stepsAvg, true))
        rows.append((L("Калории всего"), "flame.fill", kcalNow.map { fmt($0) }, kcalNow, kcalAvg, true))
        rows.append((L("Качество сна"), "moon.fill", perfNow.map { "\(Int($0))%" }, perfNow, perfAvg, true))
        rows.append((L("Вес"), "scalemass.fill", weightNow.map { LF("{0} кг", fmt($0, 1)) }, weightNow, weightOld, false))
        rows.append((L("Вариабельность"), "waveform.path.ecg", hrvNow.map { LF("{0} мс", fmt($0)) }, hrvNow, hrvAvg, true))
        rows.append((L("Пульс покоя"), "heart.fill", rhrNow.map { fmt($0) }, rhrNow, rhrAvg, false))
        rows.append((L("Зоны 1–3 за неделю"), "heart.circle", PulseUI.hours(zones13), zones13, nil, true))
        rows.append((L("Зоны 4–5 за неделю"), "bolt.heart.fill", PulseUI.hours(zones45), zones45, nil, true))
        rows.append((L("Силовые за неделю"), "dumbbell.fill", PulseUI.hours(strengthMin), strengthMin, nil, true))
        rows.append((L("VO₂ max"), "wind", vo2.map { fmt($0, 1) }, vo2, nil, true))
        return VStack(alignment: .leading, spacing: S.s) {
            SectionLabel(title: L("Показатели"), trailing: L("к среднему за 30 дней"))
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                        if i > 0 { RowDivider(inset: 16) }
                        HStack(spacing: 12) {
                            Image(systemName: r.1).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.accent).frame(width: 22)
                            Text(r.0).font(F.sub).foregroundStyle(Theme.text)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                HStack(spacing: 4) {
                                    Text(r.2 ?? "—").font(F.number(17)).foregroundStyle(r.2 == nil ? Theme.text3 : Theme.text)
                                    if let v = r.3, let a = r.4, a > 0, r.2 != nil {
                                        let up = v > a * 1.02, down = v < a * 0.98
                                        if up || down {
                                            Image(systemName: up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill").font(.system(size: 8))
                                                .foregroundStyle((up == r.5) ? Theme.good : Theme.fat)
                                        }
                                    }
                                }
                                if let a = r.4, r.2 != nil {
                                    Text(r.0 == L("Вес") ? LF("месяц назад {0}", fmt(a, 1)) : LF("обычно {0}", fmt(a)))
                                        .font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text3)
                                }
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    }
                }
            }
        }
    }
}
