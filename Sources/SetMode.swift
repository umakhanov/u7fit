import SwiftUI

// MARK: - How a set is logged
// Gym lifts: reps × weight.
// Pull-ups, push-ups, dips and other bodyweight moves: reps, and the weight field holds only the
// EXTRA weight (belt, plate, vest). The person's own weight comes from the latest weigh-in.
// Static holds (hangs, planche, L-sit, plank): seconds instead of reps, plus optional extra weight.
// Data model is unchanged (WorkoutSet.reps / .weight), so old workouts and sync keep working.

enum SetMode {
    case weighted, bodyweight, hold, minutes

    /// The first field is time, not repetitions.
    var isTime: Bool { self == .hold || self == .minutes }

    static func of(_ name: String, custom: [LibExercise] = []) -> SetMode {
        let n = Lang.canon(name).trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return .weighted }
        let m = KcalEngine.shared.info(n).mode
        if m == .weighted, let e = custom.first(where: { $0.name.lowercased() == n.lowercased() }), e.place == .bar || e.place == .street { return .bodyweight }
        switch m { case .weighted: return .weighted; case .bodyweight: return .bodyweight; case .hold: return .hold; case .minutes: return .minutes }
    }

    /// Sets a new exercise starts with: cardio 20 minutes, stretching 2 × 30 s, holds 3 × 30 s, the rest 3 × 10.
    static func starter(_ name: String) -> [WorkoutSet] {
        switch of(name) {
        case .minutes: return [WorkoutSet(reps: 20)]
        case .hold: return (0..<(ExerciseLibrary.isStretch(name) ? 2 : 3)).map { _ in WorkoutSet(reps: 30) }
        default: return (0..<3).map { _ in WorkoutSet(reps: 10) }
        }
    }

    /// Moves where you lift (almost) your whole body — here the total load is worth showing.
    static func liftsWholeBody(_ name: String) -> Bool {
        let n = name.lowercased()
        if n.contains(L("резинк")) || n.contains(L("австрал")) || n.contains(L("негатив")) { return false }
        return [L("подтяг"), L("выход"), L("брусья"), L("отжимания на брусьях"), L("отжимания на турнике"), L("корейские"), L("подъём перевор"), L("подъем перевор")]
            .contains { n.contains($0) }
    }

    /// Exercises done with a dumbbell in each hand. The weight field is ONE dumbbell (as gyms and strength tables count it);
    /// calories and tonnage count both.
    static func dumbbellPair(_ name: String) -> Bool { KcalEngine.shared.info(Lang.canon(name)).pair }

    var repsTitle: String { unit }
    var unit: String { self == .hold ? L("сек") : (self == .minutes ? L("мин") : L("раз")) }
    var repsPlaceholder: String { unit }
    var weightTitle: String { self == .weighted ? L("вес, кг") : L("доп. вес") }
    var weightPlaceholder: String { self == .weighted ? L("кг") : "+0" }
}

enum SetFormat {
    /// "12 раз · свой вес", "8 раз · +10 кг", "30 сек", "10 × 60 кг"
    static func line(_ s: WorkoutSet, _ mode: SetMode) -> String {
        switch mode {
        case .weighted:
            return s.weight > 0 ? LF("{0} × {1} кг", "\(fmt(s.reps))", "\(fmt(s.weight, 2))") : LF("{0} повт.", "\(fmt(s.reps))")
        case .bodyweight:
            return LF("{0} раз · ", "\(fmt(s.reps))") + (s.weight > 0 ? LF("+{0} кг", "\(fmt(s.weight, 2))") : L("свой вес"))
        case .hold:
            return LF("{0} сек", "\(fmt(s.reps))") + (s.weight > 0 ? LF(" · +{0} кг", "\(fmt(s.weight, 2))") : "")
        case .minutes:
            return LF("{0} мин", "\(fmt(s.reps))") + (s.weight > 0 ? LF(" · +{0} кг", "\(fmt(s.weight, 2))") : "")
        }
    }

    /// Compact form for one-line summaries: "10×60", "12", "8 (+10 кг)", "30 с".
    static func short(_ s: WorkoutSet, _ mode: SetMode) -> String {
        switch mode {
        case .weighted: return fmt(s.reps) + (s.weight > 0 ? "×\(fmt(s.weight, 2))" : "")
        case .bodyweight: return fmt(s.reps) + (s.weight > 0 ? LF(" (+{0} кг)", "\(fmt(s.weight, 2))") : "")
        case .hold: return LF("{0} с", "\(fmt(s.reps))") + (s.weight > 0 ? LF(" (+{0} кг)", "\(fmt(s.weight, 2))") : "")
        case .minutes: return LF("{0} мин", "\(fmt(s.reps))") + (s.weight > 0 ? LF(" (+{0} кг)", "\(fmt(s.weight, 2))") : "")
        }
    }

    /// One line for a whole exercise: "3×10 · 60 кг", "4×12 · свой вес", "12, 10, 8 (+10 кг)".
    static func summary(_ sets: [WorkoutSet], _ mode: SetMode) -> String {
        guard let first = sets.first else { return "" }
        if sets.allSatisfy({ $0.reps == first.reps && $0.weight == first.weight }) {
            let r = mode == .hold ? LF("{0} с", "\(fmt(first.reps))") : (mode == .minutes ? LF("{0} мин", "\(fmt(first.reps))") : fmt(first.reps))
            if mode == .minutes && sets.count == 1 { return r + (first.weight > 0 ? LF(" · +{0} кг", "\(fmt(first.weight, 2))") : "") }
            switch mode {
            case .weighted: return "\(sets.count)×\(r)" + (first.weight > 0 ? LF(" · {0} кг", "\(fmt(first.weight, 2))") : "")
            case .bodyweight, .hold, .minutes: return "\(sets.count)×\(r)" + (first.weight > 0 ? LF(" · +{0} кг", "\(fmt(first.weight, 2))") : (mode == .bodyweight ? L(" · свой вес") : ""))
            }
        }
        return sets.map { short($0, mode) }.joined(separator: ", ")
    }

    /// What goes in the corner of an exercise card: tonnage for lifts, total reps / seconds otherwise.
    static func total(_ sets: [WorkoutSet], _ mode: SetMode) -> String? {
        switch mode {
        case .weighted:
            let top = sets.map(\.weight).max() ?? 0
            return top > 0 ? LF("до {0} кг", "\(fmt(top, 2))") : nil
        case .bodyweight:
            let r = sets.reduce(0) { $0 + $1.reps }
            return r > 0 ? LF("{0} раз", "\(fmt(r))") : nil
        case .hold:
            let r = sets.reduce(0) { $0 + $1.reps }
            return r > 0 ? LF("{0} сек", "\(fmt(r))") : nil
        case .minutes:
            let r = sets.reduce(0) { $0 + $1.reps }
            return r > 0 ? LF("{0} мин", "\(fmt(r))") : nil
        }
    }
}

// MARK: - Shared set-editing pieces (workout editor + exercise card)

struct SetColumns: View {
    var mode: SetMode
    var repsWidth: CGFloat = 64
    var weightWidth: CGFloat = 76
    var name: String = ""
    var body: some View {
        HStack(spacing: 10) {
            Text("№").frame(width: 24)
            Text(mode.repsTitle).frame(width: repsWidth)
            Text(mode == .weighted && SetMode.dumbbellPair(name) ? L("1 гантель, кг") : mode.weightTitle)
                .lineLimit(1).minimumScaleFactor(0.7).fixedSize().frame(minWidth: weightWidth)
            Spacer()
        }
        .font(F.caption).foregroundStyle(Theme.text3)
    }
}

struct SetFields: View {
    var mode: SetMode
    @Binding var set: WorkoutSet
    var bodyWeight: Double
    var wholeBody: Bool
    var repsWidth: CGFloat = 64
    var weightWidth: CGFloat = 76
    var vPad: CGFloat = 7
    var name: String = ""

    private var badReps: Bool { !SetCheck.repsOK(mode, set.reps) }
    private var badWeight: Bool { !name.isEmpty && !SetCheck.weightOK(name, mode, set.weight) }

    var body: some View {
        HStack(spacing: 10) {
            DecimalField(placeholder: mode.repsPlaceholder, value: $set.reps, integer: true)
                .multilineTextAlignment(.center)
                .frame(width: repsWidth).padding(.vertical, vPad)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(badReps ? Theme.bad.opacity(0.18) : Theme.card2))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(badReps ? Theme.bad : .clear, lineWidth: 1.5))
            DecimalField(placeholder: mode.weightPlaceholder, value: $set.weight)
                .multilineTextAlignment(.center)
                .frame(width: weightWidth).padding(.vertical, vPad)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(badWeight ? Theme.bad.opacity(0.18) : (mode == .weighted ? Theme.card2 : Theme.card2.opacity(0.7))))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(badWeight ? Theme.bad : (mode != .weighted && set.weight > 0 ? Theme.accent.opacity(0.5) : .clear), lineWidth: badWeight ? 1.5 : 1))
            trailing
        }
    }

    @ViewBuilder private var trailing: some View {
        switch mode {
        case .weighted:
            Text(L("кг")).font(F.caption).foregroundStyle(Theme.text2)
        case .bodyweight, .hold, .minutes:
            if set.weight > 0 && wholeBody {
                Text(LF("= {0} кг", "\(fmt(bodyWeight + set.weight, 1))")).font(F.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    .lineLimit(1).minimumScaleFactor(0.8)
            } else if set.weight > 0 {
                Text(L("кг")).font(F.caption).foregroundStyle(Theme.text2)
            } else {
                Text(mode.isTime ? L("без веса") : L("свой вес")).font(F.caption).foregroundStyle(Theme.text3)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}

/// «Пиши вес одной гантели» under two-dumbbell exercises.
struct DumbbellHint: View {
    var name: String
    var mode: SetMode
    var body: some View {
        if mode == .weighted && SetMode.dumbbellPair(name) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "dumbbell.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                    .frame(width: 18).padding(.top, 1)
                Text(L("Пиши вес одной гантели: две по 12,5 кг — это 12,5. Калории и тоннаж посчитаются за обе руки."))
                    .font(F.caption).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.accent.opacity(0.08)))
        }
    }
}

/// One short explanation under the set list, so nobody types their own body weight into the field.
struct SetModeHint: View {
    var mode: SetMode
    var bodyWeight: Double
    var hasWeighIn: Bool

    var body: some View {
        if mode != .weighted {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: mode.isTime ? "timer" : "figure.strengthtraining.functional")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
                    .frame(width: 18).padding(.top, 1)
                Text(text).font(F.caption).foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.accent.opacity(0.08)))
        }
    }

    private var text: String {
        let own = hasWeighIn ? LF("Твой вес — {0} кг, берём его из последнего взвешивания.", "\(fmt(bodyWeight, 1))") : L("Свой вес мы возьмём из взвешивания — взвесься в профиле.")
        switch mode {
        case .bodyweight:
            return own + L(" В «доп. вес» пиши только то, что вешал на пояс или жилет. Без веса — оставь пустым.")
        case .hold:
            return L("Пиши, сколько секунд держал. Доп. вес — только если вешал пояс или блин.")
        case .minutes:
            return L("Пиши, сколько минут занимался. Калории посчитаем по времени и твоему весу.")
        case .weighted:
            return ""
        }
    }
}


/// «Твои результаты»: personal best and the last sessions of one exercise.
struct ExerciseHistoryCard: View {
    @EnvironmentObject var store: Store
    var name: String

    var body: some View {
        let mode = SetMode.of(name, custom: store.db.customExercises ?? [])
        let rows = store.history(for: name)
        let best = store.records.first { $0.name.lowercased() == name.lowercased() }
        if !rows.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Eyebrow(L("Твои результаты"))
                        Spacer()
                        if let best {
                            Text(LF("рекорд {0}", "\(best.text)")).font(F.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    if mode == .weighted {
                        let b = Strength.bests(name, in: store.db.workouts, custom: store.db.customExercises ?? [])
                        if b.e1rm > 0 {
                            HStack(spacing: 8) {
                                Image(systemName: "bolt.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.accent)
                                Text(LF("Расчётный максимум на 1 раз: {0} кг", "\(fmt(b.e1rm, 1))")).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text)
                            }
                        }
                    }
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(DF.dayTitle(r.date)).font(F.sub.weight(.semibold)).foregroundStyle(i == 0 ? Theme.text : Theme.text2)
                                .frame(width: 92, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
                            Text(SetFormat.summary(r.sets, mode)).font(F.sub).foregroundStyle(i == 0 ? Theme.text : Theme.text2)
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
    }
}
