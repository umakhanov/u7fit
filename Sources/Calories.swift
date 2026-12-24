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
    var kcalMode: KcalEngine.Mode { self == .weighted ? .weighted : (self == .bodyweight ? .bodyweight : .hold) }
}

/// What the day burned on top of ordinary life, split by where it came from.
struct DayBurn: Equatable {
    var workout = 0.0
    var steps = 0.0
    var watch = 0.0          // watch / ring activity outside logged workouts
    var overlapped = false   // couldn't tell watch and workout apart by time — the larger one was taken
    var total: Double { overlapped ? max(workout, watch) : workout + steps + watch }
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
        // Apple Health first; straight from WHOOP only when the phone has nothing for the day — never both
        let direct = (d?.acts ?? []).isEmpty && active == 0
        let acts = direct ? whoopActs(on: day) : (d?.acts ?? [])
        var used = Set<Int>(), windows: [(Date, Date)] = [], matchedKcal = 0.0, allMatched = true
        for w in list {
            var kcal = netKcal(w)
            if let i = matchedAct(w, in: acts, used: used) {
                used.insert(i)
                let a = acts[i]
                windows.append((a.start, a.start.addingTimeInterval(a.min * 60)))
                if let k = a.kcal {
                    matchedKcal += k
                    // a run or a ride: the watch measured it, that beats the average formula; strength is counted by its sets
                    if !w.isSetBased && w.manual != true { kcal = k }
                } else { allMatched = false }
            } else if w.timed != true { allMatched = false }
            if w.timed == true { windows.append((w.date, w.date.addingTimeInterval(w.durationMin * 60))) }
            out.workout += kcal
        }
        out.workout = out.workout.rounded()
        // pulse recorded for hours: count it minute by minute, leaving the workout minutes to the workout
        if let h = hrActiveKcal(on: day) {
            let known = list.allSatisfy { $0.timed == true } || (allMatched && !list.isEmpty)
            if list.isEmpty { out.watch = h.rounded() }
            else if known, let mins = d?.mins, mins.count == 1440 {
                out.watch = hrKcal(mins, rest: d?.rest ?? 0, on: day, skipping: windows).rounded()
            } else { out.watch = h.rounded(); out.overlapped = true }
            return out
        }
        // the watch's own active energy
        if active > 0 {
            let a = active
            let sum = acts.reduce(0) { $0 + ($1.kcal ?? 0) }
            if sum > 0, a <= sum * 1.1 {
                // WHOOP writes energy only for activities: what isn't ours is another activity; steps come from the phone
                let other = max(0, a - matchedKcal)
                if list.isEmpty || allMatched || other == 0 { out.watch = other.rounded(); out.steps = max(0, stepsKcal(on: day) - other).rounded() }
                else { out.watch = max(other, stepsKcal(on: day)).rounded(); out.overlapped = true }
                return out
            }
            let everyday = db.profile.activity.baseSteps * currentWeight * 0.0004
            out.watch = max(0, a - matchedKcal - everyday).rounded()
            out.overlapped = !list.isEmpty && !(allMatched && matchedKcal > 0)
            return out
        }
        let steps = withSteps ? stepsKcal(on: day) : 0
        if direct && !acts.isEmpty {   // WHOOP activities that aren't among our workouts
            let other = acts.indices.filter { !used.contains($0) }.reduce(0) { $0 + (acts[$1].kcal ?? 0) }
            if other > 0 && used.count < list.count { out.watch = max(other, steps).rounded(); out.overlapped = true }
            else { out.watch = other.rounded(); out.steps = max(0, steps - other).rounded() }
            return out
        }
        out.steps = steps
        return out
    }

    /// Extra calories burned on top of normal life.
    func burned(on day: Date) -> Double { dayBurn(on: day).total.rounded() }

    /// «тренировка 180 · шаги 60 · часы 40»
    func burnSplit(on day: Date) -> String? {
        let b = dayBurn(on: day)
        guard b.total > 0 else { return nil }
        var p: [String] = []
        if b.workout > 0 { p.append(LF("тренировка {0}", fmt(b.workout))) }
        if b.steps > 0 { p.append(LF("шаги {0}", fmt(b.steps))) }
        if b.watch > 0 { p.append(LF("часы {0}", fmt(b.watch))) }
        return p.joined(separator: " · ") + (b.overlapped && b.workout > 0 && b.watch > 0 ? " — " + L("взято большее: по времени их не разделить") : "")
    }

    /// Active calories from per-minute pulse, without the given time windows.
    func hrKcal(_ mins: [Int], rest: Double, on day: Date, skipping: [(Date, Date)]) -> Double {
        let start = Calendar.current.startOfDay(for: day)
        let skip = skipping.map { (Int($0.0.timeIntervalSince(start) / 60), Int(($0.1.timeIntervalSince(start) / 60).rounded(.up))) }
        return mins.indices.reduce(0.0) { sum, i in
            if mins[i] <= 0 || skip.contains(where: { i >= $0.0 && i < $0.1 }) { return sum }
            return sum + hrMinuteKcal(mins[i], dayRest: rest)
        }
    }

    func hrMinuteKcal(_ bpm: Int, dayRest: Double) -> Double {
        let rest = min(hrBaseline, dayRest > 30 ? dayRest : hrBaseline), span = max(hrMax - rest, 40)
        let r = max(0, min(1, (Double(bpm) - rest) / span))
        guard r >= 0.35 else { return 0 }
        let hr = Double(bpm), w = currentWeight, a = Double(age)
        let gross = db.profile.sex == .male ? (-55.0969 + 0.6309 * hr + 0.1988 * w + 0.2017 * a) / 4.184
                                            : (-20.4022 + 0.4472 * hr - 0.1263 * w + 0.074 * a) / 4.184
        return max(0, gross - bmr / 1440)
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
    static func maxReps(_ mode: SetMode) -> Double { mode == .hold ? KcalEngine.shared.t.maxHold : KcalEngine.shared.t.maxReps }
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
            out.append(.init(kind: .wrong, text: mode == .hold ? LF("Слишком долго: можно до {0} секунд за подход.", fmt(maxReps(mode)))
                                                               : LF("Слишком много повторов: можно до {0} за подход.", fmt(maxReps(mode)))))
        } else if mode != .hold && reps > 100 {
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
