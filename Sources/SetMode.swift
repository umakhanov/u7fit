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
        let n = name.lowercased().trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return .weighted }
        if holds.contains(n) { return .hold }
        if let e = (custom + ExerciseLibrary.all).first(where: { $0.name.lowercased() == n }) {
            if e.place == .bar || e.place == .street { return .bodyweight }
        }
        // gym or typed by hand: recognise bodyweight moves by their name
        if n.contains("гравитрон") || n.contains("тренажёр") || n.contains("тренажер") { return .weighted }
        let keys = ["подтяг", "отжим", "брусья", "выход сил", "подъём перевор", "подъем перевор",
                    "подъём ног в висе", "подъем ног в висе", "подъём коленей", "подъем коленей", "к перекладине"]
        if keys.contains(where: { n.contains($0) }) { return .bodyweight }
        if n.hasPrefix("вис ") || (n.contains(" вис") && !n.contains("в висе")) { return .hold }
        return .weighted
    }

    /// Moves where you lift (almost) your whole body — here the total load is worth showing.
    static func liftsWholeBody(_ name: String) -> Bool {
        let n = name.lowercased()
        if n.contains("резинк") || n.contains("австрал") || n.contains("негатив") { return false }
        return ["подтяг", "выход", "брусья", "отжимания на брусьях", "отжимания на турнике", "корейские", "подъём перевор", "подъем перевор"]
            .contains { n.contains($0) }
    }

    var repsTitle: String { self == .hold ? "сек" : "раз" }
    var repsPlaceholder: String { self == .hold ? "сек" : "раз" }
    var weightTitle: String { self == .weighted ? "вес, кг" : "доп. вес" }
    var weightPlaceholder: String { self == .weighted ? "кг" : "+0" }
}

enum SetFormat {
    /// "12 раз · свой вес", "8 раз · +10 кг", "30 сек", "10 × 60 кг"
    static func line(_ s: WorkoutSet, _ mode: SetMode) -> String {
        switch mode {
        case .weighted:
            return s.weight > 0 ? "\(fmt(s.reps)) × \(fmt(s.weight, 1)) кг" : "\(fmt(s.reps)) повт."
        case .bodyweight:
            return "\(fmt(s.reps)) раз · " + (s.weight > 0 ? "+\(fmt(s.weight, 1)) кг" : "свой вес")
        case .hold:
            return "\(fmt(s.reps)) сек" + (s.weight > 0 ? " · +\(fmt(s.weight, 1)) кг" : "")
        }
    }

    /// Compact form for one-line summaries: "10×60", "12", "8 (+10 кг)", "30 с".
    static func short(_ s: WorkoutSet, _ mode: SetMode) -> String {
        switch mode {
        case .weighted: return fmt(s.reps) + (s.weight > 0 ? "×\(fmt(s.weight, 1))" : "")
        case .bodyweight: return fmt(s.reps) + (s.weight > 0 ? " (+\(fmt(s.weight, 1)) кг)" : "")
        case .hold: return "\(fmt(s.reps)) с" + (s.weight > 0 ? " (+\(fmt(s.weight, 1)) кг)" : "")
        }
    }

    /// One line for a whole exercise: "3×10 · 60 кг", "4×12 · свой вес", "12, 10, 8 (+10 кг)".
    static func summary(_ sets: [WorkoutSet], _ mode: SetMode) -> String {
        guard let first = sets.first else { return "" }
        if sets.allSatisfy({ $0.reps == first.reps && $0.weight == first.weight }) {
            let r = mode == .hold ? "\(fmt(first.reps)) с" : fmt(first.reps)
            switch mode {
            case .weighted: return "\(sets.count)×\(r)" + (first.weight > 0 ? " · \(fmt(first.weight, 1)) кг" : "")
            case .bodyweight, .hold: return "\(sets.count)×\(r)" + (first.weight > 0 ? " · +\(fmt(first.weight, 1)) кг" : (mode == .bodyweight ? " · свой вес" : ""))
            }
        }
        return sets.map { short($0, mode) }.joined(separator: ", ")
    }

    /// What goes in the corner of an exercise card: tonnage for lifts, total reps / seconds otherwise.
    static func total(_ sets: [WorkoutSet], _ mode: SetMode) -> String? {
        switch mode {
        case .weighted:
            let top = sets.map(\.weight).max() ?? 0
            return top > 0 ? "до \(fmt(top, 1)) кг" : nil
        case .bodyweight:
            let r = sets.reduce(0) { $0 + $1.reps }
            return r > 0 ? "\(fmt(r)) раз" : nil
        case .hold:
            let r = sets.reduce(0) { $0 + $1.reps }
            return r > 0 ? "\(fmt(r)) сек" : nil
        }
    }
}

// MARK: - Shared set-editing pieces (workout editor + exercise card)

struct SetColumns: View {
    var mode: SetMode
    var repsWidth: CGFloat = 64
    var weightWidth: CGFloat = 76
    var body: some View {
        HStack(spacing: 10) {
            Text("№").frame(width: 24)
            Text(mode.repsTitle).frame(width: repsWidth)
            Text(mode.weightTitle).frame(width: weightWidth)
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
            Text("кг").font(F.caption).foregroundStyle(Theme.text2)
        case .bodyweight, .hold:
            if set.weight > 0 && wholeBody {
                Text("= \(fmt(bodyWeight + set.weight, 1)) кг").font(F.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    .lineLimit(1).minimumScaleFactor(0.8)
            } else if set.weight > 0 {
                Text("кг").font(F.caption).foregroundStyle(Theme.text2)
            } else {
                Text(mode == .hold ? "без веса" : "свой вес").font(F.caption).foregroundStyle(Theme.text3)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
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
        let own = hasWeighIn ? "Твой вес — \(fmt(bodyWeight, 1)) кг, берём его из последнего взвешивания." : "Свой вес мы возьмём из взвешивания — взвесься в профиле."
        switch mode {
        case .bodyweight:
            return own + " В «доп. вес» пиши только то, что вешал на пояс или жилет. Без веса — оставь пустым."
        case .hold:
            return "Пиши, сколько секунд держал. Доп. вес — только если вешал пояс или блин."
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
                        Eyebrow("Твои результаты")
                        Spacer()
                        if let best {
                            Text("рекорд \(best.text)").font(F.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                                .lineLimit(1).minimumScaleFactor(0.8)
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
