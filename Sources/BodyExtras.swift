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

    private func timeline(_ d: HRDay, _ a: Int, _ b: Int) -> some View {
        Card { NightScrubber(segs: d.segs ?? [[a, b, 1]], pulse: store.nightPulse(day), a: a, b: b) }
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
                            Circle().fill(SleepStage.color(r.2)).frame(width: 8, height: 8)
                            Text(r.0).font(F.sub).foregroundStyle(Theme.text)
                            Text("\(Int((r.1 / all * 100).rounded()))%").font(F.caption).foregroundStyle(Theme.text3)
                            Spacer()
                            Text(PulseUI.hours(r.1)).font(F.number(15)).foregroundStyle(Theme.text)
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.card2)
                                Capsule().fill(SleepStage.color(r.2)).frame(width: max(4, g.size.width * CGFloat(r.1 / all)))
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
