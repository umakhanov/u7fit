import SwiftUI

// Calories of workouts and of the whole day. The table and tests are shared with the web app and the server.

extension KcalEngine {
    static let shared: KcalEngine = {
        guard let u = Bundle.main.url(forResource: "kcal", withExtension: "json"), let d = try? Data(contentsOf: u), let e = try? KcalEngine(data: d)
        else { fatalError("kcal.json is missing") }
        return e
    }()
}

extension SetMode {
    var kcalMode: KcalEngine.Mode {
        switch self { case .weighted: return .weighted; case .bodyweight: return .bodyweight; case .hold: return .hold; case .minutes: return .minutes }
    }
}

/// One line of «откуда калории».
struct BurnPart: Equatable, Identifiable {
    enum Source { case sets, watch, pulse, steps, met }
    var title: String
    var icon: String
    var kcal: Double
    var spread: Double       // honest share of possible error
    var source: Source
    var id: String { title + icon + "\(kcal)" }
}

/// What the day burned on top of ordinary life, split by where it came from.
struct DayBurn: Equatable {
    var workout = 0.0
    var steps = 0.0
    var watch = 0.0          // watch / ring activity and efforts by pulse outside logged workouts
    var overlapped = false   // couldn't tell watch and workout apart by time — the larger one was taken
    var parts: [BurnPart] = []
    var total: Double { overlapped ? max(workout, watch) : workout + steps + watch }
    /// Likely range of the total.
    var range: ClosedRange<Double> {
        let e = parts.reduce(0) { $0 + ($1.kcal * $1.spread) * ($1.kcal * $1.spread) }.squareRoot()
        let lo = max(0, total - e)
        return (lo / 10).rounded() * 10 ... max((lo / 10).rounded() * 10, ((total + e) / 10).rounded() * 10)
    }
}

extension Store {
    /// Body weight known on that day (last weigh-in before its end, else the first one after).
    func weight(at date: Date) -> Double {
        let w = sortedWeights
        return (w.last { $0.date <= date.addingTimeInterval(86400) } ?? w.first)?.kg ?? 70
    }

    /// Calories above resting.
    /// Cardio, yoga, sports: MET × body weight × time. Strength: light activity between sets + the work of every set.
    func estimateCalories(type: WorkoutType, minutes: Double, exercises: [ExerciseEntry] = [], bodyWeight: Double? = nil) -> Double {
        let bw = bodyWeight ?? currentWeight
        guard exercises.contains(where: { !$0.sets.isEmpty }), type == .strength || type == .other else {
            return (max(0, type.met - 1) * bw * minutes / 60).rounded()
        }
        let custom = db.customExercises ?? []
        return KcalEngine.shared.strength(exercises.map { ex in
            (Lang.canon(ex.name), ex.sets.map { KcalSet(reps: $0.reps, weight: $0.weight) }, SetMode.of(ex.name, custom: custom).kcalMode)
        }, bodyWeight: bw, minutes: minutes)
    }

    /// Work part of one exercise (without the time between sets).
    func exerciseKcal(_ ex: ExerciseEntry, bodyWeight: Double? = nil) -> Double {
        let bw = bodyWeight ?? currentWeight, n = Lang.canon(ex.name)
        let m = SetMode.of(ex.name, custom: db.customExercises ?? []).kcalMode
        return ex.sets.reduce(0) { $0 + KcalEngine.shared.setKcal(n, reps: $1.reps, weight: $1.weight, bodyWeight: bw, mode: m) }
    }

    func idleKcal(minutes: Double, bodyWeight: Double? = nil) -> Double {
        KcalEngine.shared.idle(bodyWeight: bodyWeight ?? currentWeight, minutes: minutes)
    }

    // MARK: Day

    private func netKcal(_ x: Workout) -> Double {
        // workouts saved before 3.8 stored gross MET kcal — take the resting part out
        (x.manual == true || x.netKcal == true) ? x.calories : x.calories * max(0, x.type.met - 1) / x.type.met
    }

    /// Does this watch activity look like the same kind of training?
    static func sameKind(_ t: WorkoutType, _ kind: String) -> Bool {
        let k: [String]
        switch t {
        case .strength, .other: k = ["Силовая", "Кросс-тренинг", "Интервальная", "Активность", "Пресс"]
        case .cardio: k = ["Эллипс", "Гребля", "Лестница", "Интервальная", "Скакалка", "Танцы", "Активность"]
        case .run: k = ["Бег"]
        case .walk: k = ["Ходьба", "Поход"]
        case .cycling: k = ["Велосипед"]
        case .swim: k = ["Плавание"]
        case .martial: k = ["Единоборства"]
        case .yoga: k = ["Йога", "Растяжка"]
        }
        return k.contains { $0 == kind || L($0) == kind }
    }

    /// The watch's record of this workout: by time when the timer ran, else the nearest one of the same kind that day.
    func matchedAct(_ w: Workout, in acts: [HealthAct], used: Set<Int> = []) -> Int? {
        let free = acts.indices.filter { !used.contains($0) }
        if w.timed == true {
            let a = w.date, b = w.date.addingTimeInterval(w.durationMin * 60)
            return free.map { i -> (Int, Double) in
                let s = acts[i].start, e = s.addingTimeInterval(acts[i].min * 60)
                return (i, min(b, e).timeIntervalSince(max(a, s)))
            }.filter { $0.1 > 60 }.max { $0.1 < $1.1 }?.0
        }
        return free.filter { Store.sameKind(w.type, acts[$0].kind) }
            .min { abs(acts[$0].start.timeIntervalSince(w.date)) < abs(acts[$1].start.timeIntervalSince(w.date)) }
    }

    func dayBurn(on day: Date) -> DayBurn {
        var out = DayBurn()
        let list = workouts(on: day), d = hrDay(day)
        let withSteps = db.profile.countSteps != false
        let active = withSteps ? db.activeKcal?[Store.activeDayKey(day)] ?? 0 : 0
        let watchEnergy = d?.hkWatch != false       // the phone's own estimate is built from the same steps
        // Apple Health first; straight from WHOOP only when the phone has nothing for the day — never both
        let direct = (d?.acts ?? []).isEmpty && (active == 0 || !watchEnergy)
        let acts = direct ? whoopActs(on: day) : (d?.acts ?? [])
        let dayStart = Calendar.current.startOfDay(for: day)
        let pulse = d.map { $0.n >= 120 } ?? false
        var bouts = pulse ? (d?.bouts ?? []) : []
        var used = Set<Int>(), matchedKcal = 0.0, allMatched = true, footSteps = 0.0

        /// An effort already counted by a workout or a watch activity: what is left of it outside that time.
        func cut(_ a: Date, _ b: Date) {
            let x = Int(a.timeIntervalSince(dayStart) / 60), y = Int((b.timeIntervalSince(dayStart) / 60).rounded(.up))
            bouts = bouts.flatMap { e -> [PulseBout] in
                guard min(e.end, y) > max(e.start, x) else { return [e] }
                return [(e.start, x), (y, e.end)].filter { $0.1 - $0.0 >= BodyMath.boutMinutes }.map { p in
                    var r = e
                    if let s = e.steps { r.steps = s * Double(p.1 - p.0) / max(1, e.minutes) }
                    r.start = p.0; r.end = p.1
                    return r
                }
            }
        }

        for w in list {
            var kcal = netKcal(w), src: BurnPart.Source = w.isSetBased ? .sets : .met
            if w.type == .run { footSteps += w.durationMin * 150 } else if w.type == .walk { footSteps += w.durationMin * 100 }
            let end = w.date.addingTimeInterval(w.durationMin * 60)
            if let i = matchedAct(w, in: acts, used: used) {
                used.insert(i)
                let a = acts[i]
                cut(a.start, a.start.addingTimeInterval(a.min * 60))
                if let k = a.kcal {
                    matchedKcal += k
                    // a run or a ride: the watch measured it, that beats the average formula; strength is counted by its sets
                    if !w.isSetBased && w.manual != true { kcal = k; src = .watch }
                } else { allMatched = false }
            } else if w.timed == true {
                if !w.isSetBased, w.manual != true, w.type != .yoga, let k = pulseKcal(from: w.date, to: end) { kcal = k; src = .pulse }
            } else {
                allMatched = false
                // no start time: the longest effort of the day that could be it belongs to this workout
                let fits = bouts.filter { b in w.isSetBased ? (b.effective == nil || b.effective == .strength) : (b.effective != .strength && b.effective != BodyMath.Kind.none) }
                if let b = fits.max(by: { $0.minutes < $1.minutes }) {
                    if !w.isSetBased, w.manual != true, w.type != .yoga, b.minutes > w.durationMin * 0.6, b.minutes < w.durationMin * 1.7 {
                        kcal = boutKcal(b, kind: .cardio); src = .pulse
                    }
                    bouts.removeAll { $0 == b }
                }
            }
            if w.timed == true { cut(w.date, end) }
            out.workout += kcal
            out.parts.append(BurnPart(title: w.displayTitle, icon: w.type.icon, kcal: kcal.rounded(), spread: src == .sets ? 0.3 : (src == .met ? 0.3 : 0.2), source: src))
        }
        out.workout = out.workout.rounded()
        func add(_ t: String, _ i: String, _ k: Double, _ s: Double, _ src: BurnPart.Source) {
            if k >= 1 { out.parts.append(BurnPart(title: t, icon: i, kcal: k.rounded(), spread: s, source: src)) }
        }
        let sum = acts.reduce(0) { $0 + ($1.kcal ?? 0) }
        let onlyActs = sum > 0 && active <= sum * 1.1

        // a watch that counts the whole day (Apple Watch, Garmin…) beats everything we can estimate
        if active > 0, watchEnergy, !onlyActs, !(pulse && d?.hkWatch == nil) {
            let everyday = db.profile.activity.baseSteps * currentWeight * 0.0004
            out.watch = max(0, active - matchedKcal - everyday).rounded()
            out.overlapped = !list.isEmpty && !(allMatched && matchedKcal > 0)
            add(L("Движение за день по часам"), "applewatch", out.watch, 0.2, .watch)
            return out
        }
        // other activities the watch recorded
        for i in acts.indices where !used.contains(i) {
            guard let k = acts[i].kcal, k > 0 else { continue }
            cut(acts[i].start, acts[i].start.addingTimeInterval(acts[i].min * 60))
            out.watch += k
            add(L(acts[i].kind), "applewatch", k, 0.25, .watch)
        }
        // efforts nobody named: by pulse
        var blind = 0.0
        for b in bouts {
            let k = boutKcal(b)
            out.watch += k
            if let s = b.steps { footSteps += s } else { blind += k }
            add(boutTitle(b), boutIcon(b), k, BodyMath.spread(b.effective), .pulse)
        }
        out.watch = out.watch.rounded()
        if withSteps {
            let extra = max(0, steps(on: day) - footSteps - db.profile.activity.baseSteps) * currentWeight * 0.0004
            let fromActs = acts.indices.filter { !used.contains($0) }.reduce(0) { $0 + (acts[$1].kcal ?? 0) }
            out.steps = max(0, extra - blind - fromActs).rounded()
            add(L("Шаги сверх обычных"), "figure.walk", out.steps, 0.2, .steps)
        }
        return out
    }

    /// «Пробежка 17:10 – 17:52»
    func boutTitle(_ b: PulseBout) -> String {
        let n: String
        switch b.effective {
        case .cardio?: n = L("Бег, ходьба, кардио")
        case .strength?: n = L("Силовая")
        case .light?: n = L("Лёгкая активность")
        case BodyMath.Kind.none?: n = L("Не тренировка")
        case nil: n = L("Пульс был повышен")
        }
        return n + " " + Store.minuteClock(b.start) + "–" + Store.minuteClock(b.end)
    }
    func boutIcon(_ b: PulseBout) -> String {
        switch b.effective {
        case .cardio?: return "figure.run"
        case .strength?: return "dumbbell.fill"
        case .light?: return "figure.walk"
        case BodyMath.Kind.none?: return "sun.max.fill"
        case nil: return "waveform.path.ecg"
        }
    }
    static func minuteClock(_ m: Int) -> String { String(format: "%d:%02d", (m / 60) % 24, ((m % 60) + 60) % 60) }

    /// Calories of a run or a ride from its own pulse; nil when less than 60 % of its minutes were recorded.
    func pulseKcal(from a: Date, to b: Date) -> Double? {
        guard let d = hrDay(a), let mins = d.mins, mins.count == 1440 else { return nil }
        let x = max(0, Int(a.timeIntervalSince(Calendar.current.startOfDay(for: a)) / 60)), y = min(1440, x + Int(b.timeIntervalSince(a) / 60))
        guard y - x >= 5 else { return nil }
        let v = mins[x..<y].filter { $0 > 0 }
        guard Double(v.count) >= 0.6 * Double(y - x) else { return nil }
        let rest = dayRest(d)
        let load = v.reduce(0.0) { $0 + BodyMath.reserve(Double($1), rest: rest, max: hrMax) } / Double(v.count)
        return BodyMath.boutKcal(minutes: Double(y - x), load: load, weight: weight(at: a), vo2: vo2Now, kind: .cardio).rounded()
    }

    func dayRest(_ d: HRDay?) -> Double { min(hrBaseline, (d?.rest ?? 0) > 30 ? d!.rest : hrBaseline) }

    /// Extra calories burned on top of normal life.
    func burned(on day: Date) -> Double { dayBurn(on: day).total.rounded() }

    /// «тренировка 180 · шаги 60 · часы 40»
    func burnSplit(on day: Date) -> String? {
        let b = dayBurn(on: day)
        guard b.total > 0 else { return nil }
        var p: [String] = []
        if b.workout > 0 { p.append(LF("тренировка {0}", fmt(b.workout))) }
        if b.steps > 0 { p.append(LF("шаги {0}", fmt(b.steps))) }
        if b.watch > 0 { p.append(LF("по пульсу и часам {0}", fmt(b.watch))) }
        return p.joined(separator: " · ") + (b.overlapped && b.workout > 0 && b.watch > 0 ? " — " + L("взято большее: по времени их не разделить") : "")
    }
}

// MARK: - «Как посчитано»

struct KcalBreakdown: View {
    @EnvironmentObject var store: Store
    var exercises: [ExerciseEntry]
    var minutes: Double
    var bodyWeight: Double
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { haptic(); withAnimation(Motion.snappy) { open.toggle() } } label: {
                HStack {
                    Label(L("Как посчитано"), systemImage: "function").font(F.sub.weight(.semibold)).foregroundStyle(Theme.text)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text3).rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ForEach(exercises) { ex in line(ex.name.loc, store.exerciseKcal(ex, bodyWeight: bodyWeight)) }
                line(LF("Отдых и ходьба между подходами, {0} мин", fmt(minutes)), store.idleKcal(minutes: minutes, bodyWeight: bodyWeight))
                Text(LF("Это оценка сверх обмена веществ в покое. Для каждого упражнения берём вес, повторы, мышцы и твой вес {0} кг. Коэффициенты — из лабораторных измерений силовых упражнений; у разных людей реальный расход заметно отличается.", fmt(bodyWeight, 1)))
                    .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func line(_ t: String, _ k: Double) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(t).font(F.sub).foregroundStyle(Theme.text2)
            Spacer(minLength: 12)
            Text(LF("≈ {0} ккал", fmt(k))).font(F.number(14)).foregroundStyle(Theme.kcal)
        }
    }
}

// MARK: - Checking what was typed

struct SetIssue: Identifiable, Equatable {
    enum Kind { case wrong, ask, hint }
    var kind: Kind
    var text: String
    var id: String { text }
}

enum SetCheck {
    static func maxWeight(_ name: String, _ mode: SetMode) -> Double { KcalEngine.shared.maxWeight(Lang.canon(name), mode: mode.kcalMode) }
    static func maxReps(_ mode: SetMode) -> Double {
        let t = KcalEngine.shared.t
        return mode == .hold ? t.maxHold : (mode == .minutes ? t.maxMin : t.maxReps)
    }
    static func weightOK(_ name: String, _ mode: SetMode, _ w: Double) -> Bool { w <= maxWeight(name, mode) }
    static func repsOK(_ mode: SetMode, _ r: Double) -> Bool { r <= maxReps(mode) }

    static func usesBarbell(_ name: String) -> Bool {
        let n = KcalEngine.norm(Lang.canon(name))
        if n.contains("смит") || n.contains("блок") { return false }
        return n.contains("штанг") || n.contains("армейский") || n.contains("с ez-грифом")
            || ["жим лежа", "жим узким хватом", "жим лежа широким хватом", "жим на наклонной скамье", "становая тяга", "становая тяга сумо", "румынская тяга", "фронтальные приседания", "французский жим", "тяга пендлея"].contains(n)
    }

    /// Problems with the sets of one exercise. `wrong` blocks saving, `ask` needs a «да», `hint` only helps.
    static func issues(_ name: String, _ sets: [WorkoutSet], store: Store) -> [SetIssue] {
        guard !name.isEmpty else { return [] }
        let mode = SetMode.of(name, custom: store.db.customExercises ?? [])
        var out: [SetIssue] = []
        let top = sets.map(\.weight).max() ?? 0, limit = maxWeight(name, mode)
        if top > limit {
            out.append(.init(kind: .wrong, text: LF("{0} кг здесь не бывает — проверь вес. Для этого упражнения можно до {1} кг.", fmt(top, 2), fmt(limit))))
        }
        let reps = sets.map(\.reps).max() ?? 0
        if reps > maxReps(mode) {
            out.append(.init(kind: .wrong, text: mode == .minutes ? LF("Слишком долго: можно до {0} минут за раз.", fmt(maxReps(mode)))
                                                               : mode == .hold ? LF("Слишком долго: можно до {0} секунд за подход.", fmt(maxReps(mode)))
                                                               : LF("Слишком много повторов: можно до {0} за подход.", fmt(maxReps(mode)))))
        } else if !mode.isTime && reps > 100 {
            out.append(.init(kind: .ask, text: LF("Точно {0} повторов за один подход?", fmt(reps))))
        }
        let ids = Set(sets.map(\.id))
        let before = store.history(for: name).filter { h in !h.sets.contains { ids.contains($0.id) } }.flatMap(\.sets).map(\.weight).max() ?? 0
        if top <= limit, before > 0, top > before * 1.5, top - before >= 15 {
            out.append(.init(kind: .ask, text: LF("Точно {0} кг? В прошлый раз было {1} кг.", fmt(top, 2), fmt(before, 2))))
        }
        if mode == .weighted, usesBarbell(name), sets.contains(where: { $0.weight == 0 && $0.reps > 0 }) {
            out.append(.init(kind: .hint, text: L("Вес пустой. Гриф тоже считается: олимпийский весит 20 кг.")))
        }
        return out
    }

    static func wrong(_ exercises: [ExerciseEntry], store: Store) -> Bool {
        exercises.contains { issues($0.name, $0.sets, store: store).contains { $0.kind == .wrong } }
    }
    static func question(_ exercises: [ExerciseEntry], store: Store) -> String? {
        let q = exercises.flatMap { ex in issues(ex.name, ex.sets, store: store).filter { $0.kind == .ask }.map { ex.name.loc + ": " + $0.text } }
        return q.isEmpty ? nil : q.joined(separator: "\n")
    }
}

struct SetIssuesView: View {
    @EnvironmentObject var store: Store
    var name: String
    @Binding var sets: [WorkoutSet]

    var body: some View {
        let list = SetCheck.issues(name, sets, store: store)
        ForEach(list) { i in
            let c = i.kind == .wrong ? Theme.bad : (i.kind == .ask ? Theme.fat : Theme.accent)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: i.kind == .hint ? "lightbulb.fill" : "exclamationmark.triangle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(c).padding(.top, 1)
                Text(i.text).font(F.caption).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if i.kind == .hint {
                    Button(L("Поставить 20")) {
                        haptic()
                        for j in sets.indices where sets[j].weight == 0 { sets[j].weight = 20 }
                    }
                    .font(F.caption.weight(.bold)).foregroundStyle(Theme.accent).buttonStyle(.borderless)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.opacity(0.12)))
        }
    }
}

// MARK: - Real burn from the diary

extension Store {
    /// Eaten and weight over the last 4 weeks → what the body really spends on an ordinary day. Adults only, and only as an offer.
    var diaryTDEE: (kcal: Double, days: Int, delta: Double, goal: Double)? {
        guard !isTeen else { return nil }
        let from = Calendar.current.startOfDay(for: Date().adding(days: -28))
        let w = sortedWeights.filter { $0.date >= from }
        guard let a = w.first, let b = w.last else { return nil }
        let span = b.date.timeIntervalSince(a.date) / 86400
        // full days only: at least three meals' worth of food was written down
        let days = (1...28).map { Date().adding(days: -$0) }.filter { $0 >= a.date.addingTimeInterval(-86400) && $0 <= b.date.addingTimeInterval(86400) }
            .filter { totals(on: $0).kcal >= 0.65 * calorieGoal && Set(entries(on: $0).map(\.meal)).count >= 2 }
        guard Double(days.count) >= 0.7 * span, let all = BodyMath.realTDEE(eaten: days.map { totals(on: $0).kcal }, firstKg: a.kg, lastKg: b.kg, days: span) else { return nil }
        // workouts are added to the day separately, so they are taken out here
        let extra = days.reduce(0) { $0 + burned(on: $1) } / Double(days.count)
        let base = max(bmr * 1.1, all - extra)
        let diff = autoKcal - tdee
        let goal = (max(db.profile.sex == .male ? 1500 : 1200, base + diff) / 10).rounded() * 10
        return ((base / 10).rounded() * 10, days.count, b.kg - a.kg, goal)
    }
}
