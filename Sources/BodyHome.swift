import SwiftUI

// «Тело»: answer first (three rings and one sentence), then the day by minutes, the night, calories, health, stress and trends.
// A card appears only when there is something to show; what the device can't give is said once, in «Мои устройства».

extension Store {
    /// Load when there is no pulse: from the calories of workouts and steps.
    func dayLoad(_ day: Date) -> (value: Double, byPulse: Bool)? {
        if let s = strain(day) { return (s, true) }
        let k = dayBurn(on: day).total
        return k >= 20 ? ((100 * (1 - exp(-k / 750))).rounded(), false) : nil
    }

    var restNights: Int { (db.hr ?? [:]).values.filter { $0.nightRest != nil }.count }

    /// What to do today, in one sentence.
    func bodyAdvice(_ day: Date) -> String {
        let load = dayLoad(day)?.value ?? 0, now = Calendar.current.isDateInToday(day)
        guard let r = recovery(day) else {
            if let m = hrDay(day)?.sleepMin, m < sleepNeedHours * 48 { return L("Сна мало. Сегодня лучше тренироваться легче и лечь раньше.") }
            if !hasPulseData { return now ? L("Нагрузку считаю по шагам и тренировкам. Часы добавят сон и восстановление.") : L("За этот день есть только шаги и тренировки.") }
            return restNights < BodyMath.nightsNeeded ? LF("Узнаю тебя: {0} ночи из {1}. Потом появится восстановление.", "\(min(restNights, BodyMath.nightsNeeded))", "\(BodyMath.nightsNeeded)")
                                                      : L("Этой ночью пульс не записался, поэтому восстановления нет.")
        }
        let t = strainTarget(r)
        guard now else { return r >= 67 ? L("Тело было готово к нагрузке.") : (r >= 34 ? L("Восстановление было средним.") : L("Телу нужен был отдых.")) }
        if load > Double(t.upperBound) { return L("Нагрузки на сегодня достаточно. Дальше — отдых, еда и сон.") }
        if load >= Double(t.lowerBound) { return LF("Нагрузка уже в нужном коридоре: {0}–{1}. Можно закончить на этом.", "\(t.lowerBound)", "\u{2060}\(t.upperBound)") }
        return r >= 67 ? LF("Тело готово. Можно тренироваться в полную силу, цель по нагрузке {0}–{1}.", "\(t.lowerBound)", "\u{2060}\(t.upperBound)")
            : (r >= 34 ? LF("Восстановился частично. Подойдёт обычная тренировка, цель по нагрузке {0}–{1}.", "\(t.lowerBound)", "\u{2060}\(t.upperBound)")
                       : LF("Тело устало. Прогулка, растяжка или отдых, нагрузка до {0}.", "\(t.upperBound)"))
    }

    /// Sleep, efforts and workouts on the axis of the day.
    func dayBands(_ day: Date) -> [ChartBand] {
        var out: [ChartBand] = []
        let start = Calendar.current.startOfDay(for: day)
        func m(_ d: Date) -> Int { Int(d.timeIntervalSince(start) / 60) }
        if let d = hrDay(day) {
            if let a = d.sleepStart, let b = d.sleepEnd, b > 180 { out.append(ChartBand(start: max(0, a - 180), end: min(1439, b - 180), color: SleepStage.color(4), title: L("Сон"), icon: "moon.fill")) }
            for b in d.bouts ?? [] where b.effective != BodyMath.Kind.none { out.append(ChartBand(start: b.start, end: b.end, color: Theme.kcal, title: boutName(b.effective), icon: boutIcon(b))) }
            for a in d.acts ?? [] { out.append(ChartBand(start: max(0, m(a.start)), end: min(1439, m(a.start) + Int(a.min)), color: Theme.good, title: L(a.kind), icon: "applewatch")) }
        }
        for w in workouts(on: day) where w.timed == true { out.append(ChartBand(start: max(0, m(w.date)), end: min(1439, m(w.date) + Int(w.durationMin)), color: Theme.accent, title: w.displayTitle, icon: w.type.icon)) }
        return out
    }

    func boutName(_ k: BodyMath.Kind?) -> String {
        switch k {
        case .cardio?: return L("Бег, ходьба, кардио")
        case .strength?: return L("Силовая")
        case .light?: return L("Лёгкая активность")
        case BodyMath.Kind.none?: return L("Не тренировка")
        case nil: return L("Пульс был повышен")
        }
    }

    /// Efforts nobody explained yet and no workout covers.
    func openBouts(_ day: Date) -> [PulseBout] {
        let start = Calendar.current.startOfDay(for: day)
        let busy = workouts(on: day).filter { $0.timed == true }.map { ($0.date, $0.durationMin) } + (hrDay(day)?.acts ?? []).map { ($0.start, $0.min) }
        return (hrDay(day)?.bouts ?? []).filter { b in
            b.effective == nil && !busy.contains { a, len in
                let x = Int(a.timeIntervalSince(start) / 60)
                return min(b.end, x + Int(len)) - max(b.start, x) > (b.end - b.start) / 2
            }
        }
    }

    /// Pulse from 21:00 of the evening before to 11:00.
    func nightPulse(_ day: Date) -> [Int] {
        let p = hrDay(day.adding(days: -1))?.mins, t = hrDay(day)?.mins
        return (p?.count == 1440 ? Array(p![1260..<1440]) : Array(repeating: 0, count: 180)) + (t?.count == 1440 ? Array(t![0..<900]) : Array(repeating: 0, count: 900))
    }
}

struct BodyView: View {
    @EnvironmentObject var store: Store
    @ObservedObject var pulse = PulseManager.shared
    @ObservedObject var health = HealthManager.shared
    @ObservedObject var whoop = WhoopStore.shared
    @State private var day = Date()
    @State private var showWhoop = false
    @State private var showConnect = false
    @State private var showSleep = false

    private var live: Bool { pulse.status == .connected && pulse.bpm > 0 }

    var body: some View {
        let d = store.hrDay(day)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.m) {
                    PageHeader(title: L("Тело")) { pill }
                    BodyDayBar(day: $day)
                    BodyHero(day: day, onSleep: { showSleep = true }).appearIn(0)
                    if !store.hasPulseData && !whoop.connected { connectCard.appearIn(1) }
                    WhoopCard(day: day) { showWhoop = true }
                    ForEach(store.openBouts(day).prefix(1)) { b in BoutQuestion(day: day, bout: b).id(b.start) }
                    if let d, let mins = d.mins, mins.count == 1440, d.n > 0 { PulseDayCard(day: day, d: d, mins: mins).appearIn(1) }
                    if let d, d.sleepMin != nil { NightCard(day: day, d: d) { showSleep = true }.appearIn(2) }
                    BurnCard(day: day).appearIn(3)
                    if d != nil { HealthGrid(day: day).appearIn(4) }
                    StressCard(day: day)
                    TrendsCard(day: day)
                    Text(L("Сон, пульс и дыхание измеряют часы. Восстановление, нагрузку и калории Flante считает сам. Это подсказки для тренировок, а не диагноз. Если что-то беспокоит, обратись к врачу."))
                        .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, S.page)
                .padding(.bottom, S.l)
            }
            .refreshable { await health.sync(store: store) }
            .tabBarRoom()
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showConnect) { PulseSheet().environmentObject(store) }
            .sheet(isPresented: $showSleep) { SleepDetailSheet(day: day).environmentObject(store) }
            .sheet(isPresented: $showWhoop) { WhoopSheet(day: day).environmentObject(store) }
            .onAppear { health.syncIfEnabled(store: store) }
        }
    }

    private var pill: some View {
        Button { haptic(); showConnect = true } label: {
            HStack(spacing: 7) {
                Image(systemName: live ? "heart.fill" : "applewatch").font(.system(size: 13, weight: .semibold)).foregroundStyle(live ? Theme.bad : (health.enabled ? Theme.good : Theme.text3))
                Text(live ? "\(pulse.bpm)" : L("Устройства")).font(live ? F.number(16) : F.sub.weight(.semibold)).foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 14).frame(height: 40)
            .background(Capsule().fill(Theme.card)).overlay(Capsule().stroke(Theme.stroke))
        }
        .buttonStyle(.plain)
    }

    private var connectCard: some View {
        Card(padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Добавь часы или кольцо")).font(F.title).foregroundStyle(Theme.text)
                ForEach([("moon.fill", L("Сон по минутам и фазам")), ("bolt.heart.fill", L("Восстановление от твоей личной нормы")), ("waveform.path.ecg", L("Пульс, который можно листать пальцем"))], id: \.1) { i, t in
                    HStack(spacing: 12) { Image(systemName: i).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent).frame(width: 24); Text(t).font(F.sub).foregroundStyle(Theme.text) }
                }
                PrimaryButton(title: L("Выбрать устройство"), icon: "plus") { haptic(.medium); showConnect = true }
            }
        }
    }
}

// MARK: - Three rings

struct BodyHero: View {
    @EnvironmentObject var store: Store
    let day: Date
    var onSleep: () -> Void
    @State private var why = false

    var body: some View {
        let r = store.recovery(day), sleep = store.hrDay(day)?.sleepMin, load = store.dayLoad(day)
        let q = sleep.map { min(1, $0 / (store.sleepNeedHours * 60)) }
        let reasons = store.recoveryWhy(day)
        Card(padding: 20) {
            VStack(spacing: 18) {
                HStack(alignment: .bottom, spacing: 0) {
                    side(q, SleepStage.color(5), sleep.map { String(format: "%d:%02d", Int($0) / 60, Int($0) % 60) }, L("Сон")).onTapGesture { if sleep != nil { haptic(); onSleep() } }
                    ZStack {
                        RingView(progress: (r ?? 0) / 100, colors: [r.map(PulseUI.recoveryColor) ?? Theme.text3], lineWidth: 13)
                        VStack(spacing: 0) {
                            if let r {
                                HStack(alignment: .firstTextBaseline, spacing: 1) { Text(fmt(r)).font(F.number(42)).contentTransition(.numericText()); Text("%").font(F.number(18)).foregroundStyle(Theme.text2) }
                            } else if store.hasPulseData && store.restNights < BodyMath.nightsNeeded {
                                Text("\(store.restNights)/\(BodyMath.nightsNeeded)").font(F.number(34))
                                Text(L("ночи")).font(F.caption).foregroundStyle(Theme.text2)
                            } else { Text("—").font(F.number(38)).foregroundStyle(Theme.text3) }
                            Text(L("Восстановление")).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text2).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 104)
                        }
                        .foregroundStyle(Theme.text)
                    }
                    .frame(width: 134, height: 134).padding(.horizontal, 6)
                    side(load.map { $0.value / 100 }, Theme.kcal, load.map { fmt($0.value) }, L("Нагрузка"), note: load?.byPulse == false ? L("по шагам") : nil)
                }
                Text(store.bodyAdvice(day)).font(F.headline).foregroundStyle(Theme.text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
                if r != nil && !reasons.isEmpty {
                    Button { haptic(); withAnimation(Motion.snappy) { why.toggle() } } label: {
                        HStack(spacing: 6) {
                            Text(L("Почему столько")).font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accent).rotationEffect(.degrees(why ? 180 : 0))
                        }
                        .frame(maxWidth: .infinity, minHeight: 30).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if why {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(reasons.enumerated()), id: \.offset) { _, x in
                                HStack(spacing: 10) {
                                    Image(systemName: x.good == nil ? "equal.circle.fill" : (x.good! ? "arrow.up.circle.fill" : "arrow.down.circle.fill")).foregroundStyle(x.good == nil ? Theme.text3 : (x.good! ? Theme.good : Theme.bad))
                                    Text(x.text).font(F.sub).foregroundStyle(Theme.text)
                                    Spacer(minLength: 0)
                                }
                            }
                            Text(L("Сравниваю с твоими последними 30 ночами, а не с другими людьми.")).font(F.caption).foregroundStyle(Theme.text3)
                        }
                    }
                }
            }
        }
    }

    private func side(_ p: Double?, _ c: Color, _ v: String?, _ t: String, note: String? = nil) -> some View {
        VStack(spacing: 8) {
            ZStack {
                RingView(progress: p ?? 0, colors: [p == nil ? Theme.text3 : c], lineWidth: 8)
                Text(v ?? "—").font(F.number(20)).foregroundStyle(v == nil ? Theme.text3 : Theme.text).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 10)
            }
            .frame(width: 72, height: 72)
            VStack(spacing: 0) {
                Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text2)
                if let note { Text(note).font(.system(size: 10)).foregroundStyle(Theme.text3) }
            }
        }
        .frame(maxWidth: .infinity).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - «Что это было?»

struct BoutQuestion: View {
    @EnvironmentObject var store: Store
    let day: Date
    let bout: PulseBout
    private let kinds: [(BodyMath.Kind, String, String)] = [(.cardio, "figure.run", L("Бег, кардио")), (.strength, "dumbbell.fill", L("Силовая")), (.light, "figure.walk", L("Ходьба")), (.none, "sun.max.fill", L("Не тренировка"))]
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text(LF("Что было с {0} до {1}?", Store.minuteClock(bout.start), Store.minuteClock(bout.end))).font(F.headline).foregroundStyle(Theme.text)
                Text(LF("Пульс держался высоким {0} мин, до {1}. По одному пульсу не отличить тренировку от жары или стресса.", fmt(bout.minutes), "\(bout.peak)")).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(kinds, id: \.1) { k in
                        Button { haptic(.medium); withAnimation(Motion.smooth) { store.labelBout(day, start: bout.start, kind: k.0) } } label: {
                            HStack(spacing: 8) { Image(systemName: k.1).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.accent).frame(width: 20); Text(k.2).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.75); Spacer(minLength: 0) }
                                .padding(.horizontal, 12).frame(minHeight: 48).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card2))
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }
        }
    }
}

// MARK: - Pulse of the day

struct PulseDayCard: View {
    @EnvironmentObject var store: Store
    let day: Date
    let d: HRDay
    let mins: [Int]
    @State private var more = false

    var body: some View {
        let last = mins.lastIndex { $0 > 0 }
        let bands = store.dayBands(day)
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(L("Пульс за день")).font(F.title).foregroundStyle(Theme.text)
                    Spacer()
                    Text(LF("{0}–{1}", fmt(d.rest), fmt(d.peak))).font(F.number(17)).foregroundStyle(Theme.text2)
                }
                PulseScrubber(mins: mins, domain: 0...1439, rest: store.dayRest(d), top: store.hrMax, bands: bands, clock: Store.minuteClock,
                              idle: last.map { LF("Последний: {0} в {1}. Веди пальцем", "\(mins[$0])", Store.minuteClock($0)) } ?? "")
                    .id(Store.hrDayKey(day))
                if !bands.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(bands.enumerated()), id: \.offset) { _, b in
                                HStack(spacing: 6) { Circle().fill(b.color).frame(width: 7, height: 7); Text("\(b.title) \(Store.minuteClock(b.start))").font(F.caption).foregroundStyle(Theme.text2) }
                                    .padding(.horizontal, 10).frame(height: 28).background(Capsule().fill(Theme.card2))
                            }
                        }
                    }
                }
                Button { haptic(); withAnimation(Motion.snappy) { more.toggle() } } label: {
                    HStack { Text(L("Время в зонах")).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text); Spacer(); Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.text3).rotationEffect(.degrees(more ? 180 : 0)) }
                        .frame(minHeight: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if more { ZoneBars(zones: d.zones) }
                if d.n < 1000 { Text(LF("Записано {0} из суток. Пропуски — это время, когда часы не прислали пульс.", PulseUI.hours(d.n))).font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }
}

struct ZoneBars: View {
    var zones: [Double]
    var body: some View {
        let top = max(zones.max() ?? 1, 1)
        VStack(spacing: 9) {
            ForEach(Array(zones.enumerated()), id: \.offset) { i, m in
                HStack(spacing: 10) {
                    Text(Zone.name(i + 1)).font(F.caption).foregroundStyle(Theme.text2).frame(width: 142, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
                    GeometryReader { g in Capsule().fill(Zone.colors[i + 1]).frame(width: max(3, g.size.width * CGFloat(m / top))) }.frame(height: 8)
                    Text(LF("{0} мин", fmt(m))).font(F.number(13)).foregroundStyle(Theme.text).frame(width: 58, alignment: .trailing)
                }
            }
        }
    }
}

// MARK: - Night

struct NightCard: View {
    @EnvironmentObject var store: Store
    let day: Date
    let d: HRDay
    var onOpen: () -> Void

    var body: some View {
        let need = store.sleepNeedHours * 60, m = d.sleepMin ?? 0
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Button { haptic(); onOpen() } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(L("Ночь")).font(F.title).foregroundStyle(Theme.text)
                        Spacer()
                        Text(PulseUI.hours(m)).font(F.number(22)).foregroundStyle(Theme.text)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.text3)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if let a = d.sleepStart, let b = d.sleepEnd, b > a {
                    NightScrubber(segs: d.segs ?? [[a, b, 1]], pulse: store.nightPulse(day), a: a, b: b).id(Store.hrDayKey(day))
                    HStack(spacing: 0) {
                        item(L("Эффективность"), "\(Int(min(100, m / Double(b - a) * 100).rounded()))%")
                        item(L("Просыпался"), d.wakeUps.map { "\($0)" } ?? "—")
                        item(L("До нормы"), m >= need ? L("хватает") : "−" + PulseUI.hours(need - m))
                    }
                }
                Text(d.sleepHK == true ? LF("Измерили: {0}", d.sleepSrc ?? L("часы")) + (d.deep == nil && d.rem == nil ? ". " + L("Фазы сна это устройство не передаёт.") : "")
                                       : L("Оценка Flante по пульсу. Фазы сна по пульсу не определить."))
                    .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private func item(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(v).font(F.number(18)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7); Text(t).font(F.caption).foregroundStyle(Theme.text2) }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Calories

struct BurnCard: View {
    @EnvironmentObject var store: Store
    let day: Date
    @State private var open = false

    private func source(_ s: BurnPart.Source) -> String {
        switch s {
        case .sets: return L("по подходам и весу")
        case .watch: return L("измерили часы")
        case .pulse: return L("по твоему пульсу")
        case .steps: return L("по шагам")
        case .met: return L("по средней формуле")
        }
    }

    var body: some View {
        let b = store.dayBurn(on: day), rest = store.bmr.rounded(), life = max(0, (store.tdee - store.bmr).rounded())
        let total = rest + life + b.total
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L("Сожжено за день")).font(F.title).foregroundStyle(Theme.text)
                    Spacer()
                    Text("≈ " + fmt(total)).font(F.number(26)).foregroundStyle(Theme.kcal)
                }
                GeometryReader { g in
                    let w = g.size.width - 4
                    HStack(spacing: 2) {
                        Rectangle().fill(Theme.text3.opacity(0.55)).frame(width: w * CGFloat(rest / max(total, 1)))
                        Rectangle().fill(Theme.protein).frame(width: w * CGFloat(life / max(total, 1)))
                        Rectangle().fill(Theme.kcal)
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 12)
                row(L("Покой"), L("сердце, дыхание, тепло. По весу, росту и возрасту"), rest, 0.1, Theme.text3)
                row(L("Обычный день"), store.isTeen ? L("дела, еда и рост. По твоей активности") : L("дела и переваривание еды. По твоей активности"), life, 0.2, Theme.protein)
                if b.parts.isEmpty {
                    HStack(spacing: 10) { Circle().fill(Theme.kcal).frame(width: 8, height: 8); Text(L("Сверх обычного дня пока ничего")).font(F.sub).foregroundStyle(Theme.text2) }
                } else {
                    ForEach(b.parts) { p in row(p.title, source(p.source), p.kcal, p.spread, Theme.kcal) }
                    Text(LF("Сверх обычного: ≈ {0} ккал, скорее всего {1}–{2}. К норме еды добавлено {3}.", fmt(b.total), fmt(b.range.lowerBound), fmt(b.range.upperBound), fmt(store.bonus(on: day))))
                        .font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                }
                labels
                if Calendar.current.isDateInToday(day) { Text(L("Покой и обычный день показаны за полные сутки.")).font(F.caption).foregroundStyle(Theme.text3) }
            }
        }
    }

    private func row(_ t: String, _ s: String, _ k: Double, _ e: Double, _ c: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(c).frame(width: 8, height: 8).padding(.top, 5)
            VStack(alignment: .leading, spacing: 1) { Text(t).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.8); Text(s).font(F.caption).foregroundStyle(Theme.text3) }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(fmt(k)).font(F.number(17)).foregroundStyle(Theme.text)
                if e > 0, k >= 20 { Text("\(fmt((k * (1 - e) / 10).rounded() * 10))–\(fmt((k * (1 + e) / 10).rounded() * 10))").font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text3) }
            }
        }
    }

    /// Answers can be changed later.
    @ViewBuilder private var labels: some View {
        let list = store.hrDay(day)?.bouts ?? []
        if !list.isEmpty {
            Button { haptic(); withAnimation(Motion.snappy) { open.toggle() } } label: {
                HStack { Text(L("Подъёмы пульса: что это было")).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text); Spacer(); Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.text3).rotationEffect(.degrees(open ? 180 : 0)) }.frame(minHeight: 32).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ForEach(list) { b in
                    HStack {
                        Text("\(Store.minuteClock(b.start))–\(Store.minuteClock(b.end))").font(F.number(15)).foregroundStyle(Theme.text)
                        Spacer()
                        Menu {
                            Button(L("Бег, кардио")) { store.labelBout(day, start: b.start, kind: .cardio) }
                            Button(L("Силовая")) { store.labelBout(day, start: b.start, kind: .strength) }
                            Button(L("Ходьба")) { store.labelBout(day, start: b.start, kind: .light) }
                            Button(L("Не тренировка")) { store.labelBout(day, start: b.start, kind: BodyMath.Kind.none) }
                        } label: {
                            HStack(spacing: 5) { Text(b.effective == nil ? L("Не знаю") : store.boutName(b.effective)).font(F.sub.weight(.semibold)); Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold)) }.foregroundStyle(Theme.accent).frame(minHeight: 36)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Health numbers

enum BodyMetric: String, CaseIterable, Identifiable {
    case recovery, sleep, load, burn, steps, rest, hrv, resp, spo2, temp, vo2, hrr, walkHR, dist, floors, exMin
    var id: String { rawValue }
    static let tiles: [BodyMetric] = [.rest, .hrv, .resp, .spo2, .temp, .vo2, .hrr, .walkHR, .exMin, .dist, .floors]

    var title: String {
        switch self {
        case .recovery: return L("Восстановление")
        case .sleep: return L("Сон")
        case .load: return L("Нагрузка")
        case .burn: return L("Калории сверх обычного")
        case .steps: return L("Шаги")
        case .rest: return L("Пульс покоя")
        case .hrv: return L("Вариабельность")
        case .resp: return L("Дыхание во сне")
        case .spo2: return L("Кислород")
        case .temp: return L("Температура")
        case .vo2: return L("VO₂ max")
        case .hrr: return L("Спад пульса за минуту")
        case .walkHR: return L("Пульс при ходьбе")
        case .dist: return L("Пешком")
        case .floors: return L("Этажи")
        case .exMin: return L("Минуты упражнений")
        }
    }
    var icon: String {
        switch self {
        case .recovery: return "bolt.heart.fill"
        case .sleep: return "moon.fill"
        case .load: return "bolt.fill"
        case .burn: return "flame.fill"
        case .steps, .dist: return "figure.walk"
        case .rest: return "heart.fill"
        case .hrv: return "waveform.path.ecg"
        case .resp: return "lungs.fill"
        case .spo2: return "drop.fill"
        case .temp: return "thermometer.medium"
        case .vo2: return "wind"
        case .hrr: return "arrow.down.heart.fill"
        case .walkHR: return "figure.walk.motion"
        case .floors: return "figure.stairs"
        case .exMin: return "figure.run"
        }
    }
    /// Short and human: what the number means.
    var about: String {
        switch self {
        case .recovery: return L("Насколько тело отдохнуло: пульс покоя, вариабельность, дыхание и сон против твоих последних 30 ночей.")
        case .sleep: return L("Сколько ты реально спал, без времени без сна.")
        case .load: return L("Как долго и насколько высоко поднимался пульс. Без пульса — по шагам и тренировкам.")
        case .burn: return L("Тренировки, шаги сверх обычных и другие нагрузки. Покой и обычный день сюда не входят.")
        case .steps: return L("Телефон и часы вместе. Один шаг считается один раз.")
        case .rest: return L("Самый спокойный пульс за ночь. Ниже обычного — хорошо, выше на несколько ударов — усталость, стресс или болезнь.")
        case .hrv: return L("Разница между ударами сердца. Выше обычного — тело отдохнуло. У разных марок цифры разные, поэтому сравниваю только ночи с одного устройства.")
        case .resp: return L("Вдохи в минуту во сне. Обычно почти не меняется, поэтому заметный рост — повод отдохнуть.")
        case .spo2: return L("Сколько кислорода в крови ночью. Часы ошибаются на пару процентов.")
        case .temp: return L("Температура кожи на запястье ночью. Важна не цифра, а отличие от твоей обычной.")
        case .vo2: return L("Выносливость: сколько кислорода тело умеет использовать. Растёт от бега и быстрой ходьбы.")
        case .hrr: return L("Насколько упал пульс за первую минуту после нагрузки. Чем быстрее падает, тем лучше форма.")
        case .walkHR: return L("Средний пульс, когда ты просто идёшь.")
        case .dist: return L("Сколько ты прошёл и пробежал.")
        case .floors: return L("Подъёмы по лестнице, примерно 3 метра каждый.")
        case .exMin: return L("Минуты, когда движение было не легче быстрой ходьбы.")
        }
    }
    func value(_ s: Store, _ day: Date) -> Double? {
        let d = s.hrDay(day)
        switch self {
        case .recovery: return s.recovery(day)
        case .sleep: return d?.sleepMin
        case .load: return s.dayLoad(day)?.value
        case .burn: let k = s.burned(on: day); return k > 0 ? k : nil
        case .steps: let k = s.steps(on: day); return k > 0 ? k : nil
        case .rest: return d?.nightRest ?? d?.hkRest
        case .hrv: return d?.hrv
        case .resp: return d?.resp
        case .spo2: return d?.spo2
        case .temp: return d?.temp
        case .vo2: return d?.vo2
        case .hrr: return d?.hrr
        case .walkHR: return d?.walkHR
        case .dist: return d?.dist
        case .floors: return d?.floors
        case .exMin: return d?.exMin
        }
    }
    func text(_ v: Double) -> String {
        switch self {
        case .recovery: return fmt(v) + "%"
        case .sleep: return PulseUI.hours(v)
        case .hrv: return LF("{0} мс", fmt(v))
        case .resp, .vo2: return fmt(v, 1)
        case .spo2: return fmt(v) + "%"
        case .temp: return fmt(v, 1) + "°"
        case .hrr: return "−" + fmt(v)
        case .dist: return Units.distance(v)
        case .exMin: return LF("{0} мин", fmt(v))
        default: return fmt(v)
        }
    }
    var bars: Bool { [.sleep, .load, .burn, .steps, .dist, .floors, .exMin].contains(self) }
    /// Smallest swing worth talking about.
    var floor: Double {
        switch self {
        case .rest: return 4
        case .hrv: return 8
        case .resp: return 1
        case .spo2: return 2
        case .temp: return 0.5
        case .walkHR: return 6
        default: return 0
        }
    }
    func base(_ s: Store, _ day: Date) -> BodyMath.Base? {
        switch self {
        case .hrv: return s.hrvBase(day)
        case .rest: return BodyMath.base(s.past(day) { $0.nightRest ?? $0.hkRest })
        case .resp: return BodyMath.base(s.past(day) { $0.resp })
        case .spo2: return BodyMath.base(s.past(day) { $0.spo2 })
        case .temp: return BodyMath.base(s.past(day) { $0.temp })
        case .walkHR: return BodyMath.base(s.past(day) { $0.walkHR })
        default: return nil
        }
    }
    func band(_ s: Store, _ day: Date) -> ClosedRange<Double>? {
        guard floor > 0, let b = base(s, day), b.n >= BodyMath.nightsNeeded else { return nil }
        let w = max(2 * b.sd, floor)
        return (b.mean - w)...(b.mean + w)
    }
    func color(_ v: Double, _ s: Store) -> Color {
        switch self {
        case .recovery: return PulseUI.recoveryColor(v)
        case .sleep: return v >= s.sleepNeedHours * 54 ? Theme.good : (v >= s.sleepNeedHours * 48 ? Theme.fat : Theme.bad)
        case .load, .burn: return Theme.kcal
        case .rest, .walkHR: return Theme.bad
        case .hrv, .hrr: return Theme.good
        default: return Theme.protein
        }
    }
}

struct HealthGrid: View {
    @EnvironmentObject var store: Store
    let day: Date
    @State private var open: BodyMetric? = nil

    var body: some View {
        let list = BodyMetric.tiles.compactMap { m in m.value(store, day).map { (m, $0) } }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: S.s) {
                SectionLabel(title: L("Здоровье"), trailing: L("к твоей норме"))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(list, id: \.0) { m, v in Button { haptic(); open = m } label: { tile(m, v) }.buttonStyle(PressStyle()) }
                }
            }
            .sheet(item: $open) { MetricSheet(metric: $0, day: day).environmentObject(store) }
        }
    }

    private func tile(_ m: BodyMetric, _ v: Double) -> some View {
        let band = m.band(store, day), n = m.base(store, day)?.n ?? 0
        let out = band.map { !$0.contains(v) } ?? false
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: m.icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(m.color(v, store))
                Text(m.title).font(F.caption).foregroundStyle(Theme.text2).lineLimit(1).minimumScaleFactor(0.75)
            }
            Text(m.text(v)).font(F.number(26)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            if let b = band {
                GeometryReader { g in
                    let w = b.upperBound - b.lowerBound, lo = b.lowerBound - w * 0.4, p = (v - lo) / (w * 1.8)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.card2)
                        Capsule().fill(Theme.good.opacity(0.35)).frame(width: g.size.width / 1.8).offset(x: g.size.width * 0.4 / 1.8)
                        Circle().fill(out ? Theme.fat : Theme.good).frame(width: 11, height: 11).overlay(Circle().stroke(Theme.card, lineWidth: 2.5)).offset(x: max(0, min(g.size.width - 11, g.size.width * CGFloat(p) - 5.5)))
                    }
                }
                .frame(height: 8)
                Text(out ? (v > b.upperBound ? L("выше обычного") : L("ниже обычного")) : L("как обычно")).font(.system(size: 11, weight: .semibold)).foregroundStyle(out ? Theme.fat : Theme.good)
            } else {
                Text(m.floor > 0 ? LF("узнаю норму: {0} из {1}", "\(min(n, BodyMath.nightsNeeded))", "\(BodyMath.nightsNeeded)") : L("история")).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text3).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cardFill))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.cardEdge))
    }
}

struct MetricSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let metric: BodyMetric
    let day: Date
    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.m) {
                    TrendBody(metric: metric, day: day)
                    Text(metric.about).font(F.body).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    if metric.floor > 0 { Text(L("Зелёная полоса — твой обычный диапазон за 30 ночей. Выход за неё — повод понаблюдать, а не диагноз.")).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .navigationTitle(metric.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Trends

struct TrendBody: View {
    @EnvironmentObject var store: Store
    let metric: BodyMetric
    let day: Date
    @State private var range = 30
    @State private var points: [TrendPoint] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("", selection: $range) { Text(L("7 дней")).tag(7); Text(L("30 дней")).tag(30); Text(L("90 дней")).tag(90) }.pickerStyle(.segmented)
            TrendScrubber(points: points, bars: metric.bars, color: { metric.color($0, store) }, format: { metric.text($0) }, band: metric.band(store, day), zero: metric == .recovery)
        }
        .task(id: "\(metric.rawValue)\(range)\(Store.hrDayKey(day))") {
            points = (0..<range).reversed().map { i in let d = day.adding(days: -i); return TrendPoint(date: d, value: metric.value(store, d)) }
        }
    }
}

struct TrendsCard: View {
    @EnvironmentObject var store: Store
    let day: Date
    @State private var metric: BodyMetric = .recovery
    private var list: [BodyMetric] { BodyMetric.allCases.filter { m in (0..<14).contains { m.value(store, day.adding(days: -$0)) != nil } } }
    var body: some View {
        let l = list
        if !l.isEmpty {
            let m = l.contains(metric) ? metric : l[0]
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L("Как меняется")).font(F.title).foregroundStyle(Theme.text)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(l) { x in
                                Button { haptic(); metric = x } label: {
                                    Text(x.title).font(F.caption.weight(.bold)).foregroundStyle(x == m ? Theme.onAccent : Theme.text2).padding(.horizontal, 14).frame(height: 36).background(Capsule().fill(x == m ? Theme.accent : Theme.card2))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    TrendBody(metric: m, day: day)
                }
            }
        }
    }
}

// MARK: - Pulse of one workout

struct WorkoutPulseCard: View {
    @EnvironmentObject var store: Store
    let workout: Workout

    /// Minutes of the day this workout took: its timer, else the watch's own record of it.
    private var window: (Int, Int)? {
        let start = Calendar.current.startOfDay(for: workout.date)
        func m(_ d: Date) -> Int { Int(d.timeIntervalSince(start) / 60) }
        if workout.timed == true { return (m(workout.date), m(workout.date) + max(1, Int(workout.durationMin.rounded(.up)))) }
        let acts = store.hrDay(workout.date)?.acts ?? []
        if let i = store.matchedAct(workout, in: acts) { return (m(acts[i].start), m(acts[i].start) + Int(acts[i].min)) }
        return nil
    }

    var body: some View {
        if let (a, b) = window, let d = store.hrDay(workout.date), let mins = d.mins, mins.count == 1440, a >= 0, b <= 1439, b > a,
           mins[a..<b].filter({ $0 > 0 }).count >= 3 {
            let v = mins[a..<b].filter { $0 > 0 }, rest = store.dayRest(d), top = store.hrMax
            let zones = (1...5).map { z in Double(v.filter { BodyMath.zone(Double($0), rest: rest, max: top) == z }.count) }
            let end = mins[max(a, b - 3)...b].max() ?? 0
            let drop = [1, 2].compactMap { k -> (Int, Int)? in b + k < 1440 && mins[b + k] > 0 && end > 0 ? (k, end - mins[b + k]) : nil }.last
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L("Пульс на тренировке")).font(F.title).foregroundStyle(Theme.text)
                    HStack(spacing: 0) {
                        item(L("Средний"), fmt(Double(v.reduce(0, +)) / Double(v.count)))
                        item(L("Максимум"), "\(v.max() ?? 0)")
                        item(drop.map { LF("Спад за {0} мин", "\($0.0)") } ?? L("Спад после"), drop.map { $0.1 > 0 ? "−\($0.1)" : "0" } ?? L("нет данных"))
                    }
                    PulseScrubber(mins: mins, domain: max(0, a - 5)...min(1439, b + 10), rest: rest, top: top,
                                  bands: [ChartBand(start: a, end: b, color: Theme.accent, title: LF("Тренировка"), icon: "dumbbell.fill")], clock: Store.minuteClock, zooms: [1440, 20], height: 170)
                    ZoneBars(zones: zones)
                    Text(L("Пульс хранится поминутно 7 дней, потом остаются итоги дня.")).font(F.caption).foregroundStyle(Theme.text3)
                }
            }
        }
    }
    private func item(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(v).font(F.number(24)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.5); Text(t).font(F.caption).foregroundStyle(Theme.text2) }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
