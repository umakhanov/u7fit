import SwiftUI

// MARK: - How a set is logged
// Gym lifts: reps × weight.
// Pull-ups, push-ups, dips and other bodyweight moves: reps, and the weight field holds only the
// EXTRA weight (belt, plate, vest). The person's own weight comes from the latest weigh-in.
// Static holds (hangs, planche, L-sit, plank): seconds instead of reps, plus optional extra weight.
// Data model is unchanged (WorkoutSet.reps / .weight), so old workouts and sync keep working.

enum SetMode {
    case weighted, bodyweight, hold

    private static let holds: Set<String> = [
        "планка", "планка на локтях", "боковая планка", "стульчик у стены", "удержание блинов",
        "вис на перекладине", "вис на одной руке", "вис на перекладине с активными лопатками",
        "передний вис", "передний вис с поджатыми ногами", "задний вис",
        "планш", "планш с поджатыми ногами", "человек-флаг",
        "стойка на руках", "стойка на руках у стены",
        "уголок (l-sit)", "уголок на брусьях", "уголок в висе"
    ]

    static func of(_ name: String, custom: [LibExercise] = []) -> SetMode {
        let n = Lang.canon(name).lowercased().trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return .weighted }
        if holds.contains(n) { return .hold }
        if let e = (custom + ExerciseLibrary.all).first(where: { $0.name.lowercased() == n }) {
            if e.place == .bar || e.place == .street { return .bodyweight }
        }
        // gym or typed by hand: recognise bodyweight moves by their name
        if n.contains(L("гравитрон")) || n.contains(L("тренажёр")) || n.contains(L("тренажер")) { return .weighted }
        let keys = [L("подтяг"), L("отжим"), L("брусья"), L("выход сил"), L("подъём перевор"), L("подъем перевор"),
                    L("подъём ног в висе"), L("подъем ног в висе"), L("подъём коленей"), L("подъем коленей"), L("к перекладине")]
        if keys.contains(where: { n.contains($0) }) { return .bodyweight }
        if n.hasPrefix(L("вис ")) || (n.contains(L(" вис")) && !n.contains(L("в висе"))) { return .hold }
        return .weighted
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
    static func dumbbellPair(_ name: String) -> Bool {
        let n = Lang.canon(name).lowercased()
        if n.contains(L("одной рук")) || n.contains(L("французск")) || n.contains(L("на блоке")) { return false }
        return n.contains(L("гантелями")) || n.contains(L("гантелей")) || n.hasPrefix(L("молотки"))
    }

    var repsTitle: String { self == .hold ? L("сек") : L("раз") }
    var repsPlaceholder: String { self == .hold ? L("сек") : L("раз") }
    var weightTitle: String { self == .weighted ? L("вес, кг") : L("доп. вес") }
    var weightPlaceholder: String { self == .weighted ? L("кг") : "+0" }
}

enum SetFormat {
    /// "12 раз · свой вес", "8 раз · +10 кг", "30 сек", "10 × 60 кг"
    static func line(_ s: WorkoutSet, _ mode: SetMode) -> String {
        switch mode {
        case .weighted:
            return s.weight > 0 ? LF("{0} × {1} кг", "\(fmt(s.reps))", "\(fmt(s.weight, 1))") : LF("{0} повт.", "\(fmt(s.reps))")
        case .bodyweight:
            return LF("{0} раз · ", "\(fmt(s.reps))") + (s.weight > 0 ? LF("+{0} кг", "\(fmt(s.weight, 1))") : L("свой вес"))
        case .hold:
            return LF("{0} сек", "\(fmt(s.reps))") + (s.weight > 0 ? LF(" · +{0} кг", "\(fmt(s.weight, 1))") : "")
        }
    }

    /// Compact form for one-line summaries: "10×60", "12", "8 (+10 кг)", "30 с".
    static func short(_ s: WorkoutSet, _ mode: SetMode) -> String {
        switch mode {
        case .weighted: return fmt(s.reps) + (s.weight > 0 ? "×\(fmt(s.weight, 1))" : "")
        case .bodyweight: return fmt(s.reps) + (s.weight > 0 ? LF(" (+{0} кг)", "\(fmt(s.weight, 1))") : "")
        case .hold: return LF("{0} с", "\(fmt(s.reps))") + (s.weight > 0 ? LF(" (+{0} кг)", "\(fmt(s.weight, 1))") : "")
        }
    }

    /// One line for a whole exercise: "3×10 · 60 кг", "4×12 · свой вес", "12, 10, 8 (+10 кг)".
    static func summary(_ sets: [WorkoutSet], _ mode: SetMode) -> String {
        guard let first = sets.first else { return "" }
        if sets.allSatisfy({ $0.reps == first.reps && $0.weight == first.weight }) {
            let r = mode == .hold ? LF("{0} с", "\(fmt(first.reps))") : fmt(first.reps)
            switch mode {
            case .weighted: return "\(sets.count)×\(r)" + (first.weight > 0 ? LF(" · {0} кг", "\(fmt(first.weight, 1))") : "")
            case .bodyweight, .hold: return "\(sets.count)×\(r)" + (first.weight > 0 ? LF(" · +{0} кг", "\(fmt(first.weight, 1))") : (mode == .bodyweight ? L(" · свой вес") : ""))
            }
        }
        return sets.map { short($0, mode) }.joined(separator: ", ")
    }

    /// What goes in the corner of an exercise card: tonnage for lifts, total reps / seconds otherwise.
    static func total(_ sets: [WorkoutSet], _ mode: SetMode) -> String? {
        switch mode {
        case .weighted:
            let top = sets.map(\.weight).max() ?? 0
            return top > 0 ? LF("до {0} кг", "\(fmt(top, 1))") : nil
        case .bodyweight:
            let r = sets.reduce(0) { $0 + $1.reps }
            return r > 0 ? LF("{0} раз", "\(fmt(r))") : nil
        case .hold:
            let r = sets.reduce(0) { $0 + $1.reps }
            return r > 0 ? LF("{0} сек", "\(fmt(r))") : nil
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

    var body: some View {
        HStack(spacing: 10) {
            DecimalField(placeholder: mode.repsPlaceholder, value: $set.reps, integer: true)
                .multilineTextAlignment(.center)
                .frame(width: repsWidth).padding(.vertical, vPad)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.card2))
            DecimalField(placeholder: mode.weightPlaceholder, value: $set.weight)
                .multilineTextAlignment(.center)
                .frame(width: weightWidth).padding(.vertical, vPad)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(mode == .weighted ? Theme.card2 : Theme.card2.opacity(0.7)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(mode != .weighted && set.weight > 0 ? Theme.accent.opacity(0.5) : .clear, lineWidth: 1))
            trailing
        }
    }

    @ViewBuilder private var trailing: some View {
        switch mode {
        case .weighted:
            Text(L("кг")).font(F.caption).foregroundStyle(Theme.text2)
        case .bodyweight, .hold:
            if set.weight > 0 && wholeBody {
                Text(LF("= {0} кг", "\(fmt(bodyWeight + set.weight, 1))")).font(F.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    .lineLimit(1).minimumScaleFactor(0.8)
            } else if set.weight > 0 {
                Text(L("кг")).font(F.caption).foregroundStyle(Theme.text2)
            } else {
                Text(mode == .hold ? L("без веса") : L("свой вес")).font(F.caption).foregroundStyle(Theme.text3)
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
                Image(systemName: mode == .hold ? "timer" : "figure.strengthtraining.functional")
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
