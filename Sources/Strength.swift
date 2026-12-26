import SwiftUI

/// Deterministic strength maths: estimated 1RM and personal records. No AI involved.
enum Strength {
    /// Epley formula, e1RM = w × (1 + reps / 30). Used for 1–12 reps: above that the estimate drifts too far.
    /// A single (1 rep) is the 1RM itself.
    static func e1rm(weight: Double, reps: Double) -> Double? {
        guard weight > 0, reps >= 1, reps <= 12 else { return nil }
        if reps == 1 { return weight }
        return weight * (1 + reps / 30)
    }

    /// Reps a weighted pull-up / dip / push-up set is worth without the belt weight:
    /// same estimated max (Epley) with body weight alone. 8 reps +10 kg at 60 kg ≈ 14 clean reps.
    static func cleanRepsEquivalent(reps: Double, extra: Double, bodyWeight bw: Double) -> Double {
        guard extra > 0, bw > 20, reps >= 1, reps <= 12 else { return reps }
        return max(reps, 30 * ((bw + extra) / bw * (1 + reps / 30) - 1)).rounded()
    }

    /// Best e1RM among sets of a weighted exercise.
    static func bestE1RM(_ sets: [WorkoutSet]) -> Double? {
        sets.compactMap { e1rm(weight: $0.weight, reps: $0.reps) }.max()
    }

    enum PRKind: String, Codable { case weight, e1rm, reps, hold, extra, minutes }

    struct PR: Identifiable, Hashable {
        var id: String { name + kind.rawValue }
        var name: String
        var kind: PRKind
        var value: Double
        var previous: Double?

        var title: String {
            switch kind {
            case .weight: return L("Рабочий вес")
            case .e1rm: return L("Расчётный максимум")
            case .reps: return L("Повторения")
            case .hold, .minutes: return L("Время")
            case .extra: return L("Доп. вес")
            }
        }
        var valueText: String {
            switch kind {
            case .weight, .e1rm: return LF("{0} кг", "\(fmt(value, 1))")
            case .extra: return LF("+{0} кг", "\(fmt(value, 1))")
            case .reps: return LF("{0} раз", "\(fmt(value))")
            case .hold: return LF("{0} сек", "\(fmt(value))")
            case .minutes: return LF("{0} мин", "\(fmt(value))")
            }
        }
        var deltaText: String? {
            guard let p = previous, p > 0 else { return nil }
            let d = value - p
            switch kind {
            case .weight, .e1rm, .extra: return LF("+{0} кг", "\(fmt(d, 1))")
            case .reps: return LF("+{0}", "\(fmt(d))")
            case .hold: return LF("+{0} с", "\(fmt(d))")
            case .minutes: return LF("+{0} мин", "\(fmt(d))")
            }
        }
    }

    /// Bests of one exercise across earlier workouts (bodyweight work: reps with no extra weight).
    struct Bests { var weight = 0.0; var e1rm = 0.0; var reps = 0.0; var hold = 0.0; var extra = 0.0; var holdExtra = 0.0 }

    static func bests(_ name: String, in workouts: [Workout], excluding id: UUID? = nil, custom: [LibExercise]) -> Bests {
        let key = Lang.canon(name).lowercased().trimmingCharacters(in: .whitespaces)
        let mode = SetMode.of(name, custom: custom)
        var b = Bests()
        for w in workouts where w.id != id {
            for ex in w.exercises where Lang.canon(ex.name).lowercased().trimmingCharacters(in: .whitespaces) == key {
                for s in ex.sets.working { add(s, mode, &b) }
            }
        }
        return b
    }

    private static func add(_ s: WorkoutSet, _ mode: SetMode, _ b: inout Bests) {
        switch mode {
        case .weighted:
            b.weight = max(b.weight, s.weight)
            if let e = e1rm(weight: s.weight, reps: s.reps) { b.e1rm = max(b.e1rm, e) }
        case .bodyweight:
            if s.weight == 0 { b.reps = max(b.reps, s.reps) } else if s.reps >= 1 { b.extra = max(b.extra, s.weight) }
        case .hold, .minutes:
            if s.weight == 0 { b.hold = max(b.hold, s.reps) } else if s.reps >= 5 { b.holdExtra = max(b.holdExtra, s.weight) }
        }
    }

    /// Records set by this workout compared with everything before it.
    /// The first time an exercise is done is not a record: there is nothing to beat yet.
    static func newRecords(in w: Workout, history: [Workout], custom: [LibExercise]) -> [PR] {
        let earlier = history.filter { $0.id != w.id && $0.date <= w.date }
        var out: [PR] = []
        for ex in w.exercises {
            let mode = SetMode.of(ex.name, custom: custom)
            let old = bests(ex.name, in: earlier, custom: custom)
            var now = Bests()
            for s in ex.sets.working { add(s, mode, &now) }
            switch mode {
            case .weighted:
                if old.weight > 0, now.weight > old.weight {
                    out.append(PR(name: ex.name, kind: .weight, value: now.weight, previous: old.weight))
                } else if old.e1rm > 0, now.e1rm > old.e1rm + 0.05 {
                    out.append(PR(name: ex.name, kind: .e1rm, value: now.e1rm, previous: old.e1rm))
                }
            case .bodyweight:
                if old.reps > 0, now.reps > old.reps { out.append(PR(name: ex.name, kind: .reps, value: now.reps, previous: old.reps)) }
                if old.extra > 0, now.extra > old.extra { out.append(PR(name: ex.name, kind: .extra, value: now.extra, previous: old.extra)) }
            case .hold, .minutes:
                if old.hold > 0, now.hold > old.hold { out.append(PR(name: ex.name, kind: mode == .minutes ? .minutes : .hold, value: now.hold, previous: old.hold)) }
                if old.holdExtra > 0, now.holdExtra > old.holdExtra { out.append(PR(name: ex.name, kind: .extra, value: now.holdExtra, previous: old.holdExtra)) }
            }
        }
        return out
    }
}

/// «Новый рекорд»: shown after a workout that beat earlier results.
struct RecordsSheet: View {
    let records: [Strength.PR]
    var rankUps: [Ranks.RankUp] = []
    @Environment(\.dismiss) private var dismiss
    private var anyDown: Bool { rankUps.contains { $0.isDown } }
    private var onlyDown: Bool { records.isEmpty && !rankUps.isEmpty && rankUps.allSatisfy { $0.isDown } }
    @State private var shown = false

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 10)
            ZStack {
                Circle().fill(Theme.accent.opacity(0.14)).frame(width: 150, height: 150).scaleEffect(shown ? 1 : 0.4)
                Circle().stroke(Theme.accent.opacity(0.35), lineWidth: 2).frame(width: 118, height: 118).scaleEffect(shown ? 1 : 0.6)
                Image(systemName: !records.isEmpty ? "trophy.fill" : (onlyDown ? "arrow.down.circle.fill" : "shield.lefthalf.filled")).font(.system(size: 52, weight: .bold)).foregroundStyle(Theme.accent)
                    .scaleEffect(shown ? 1 : 0.3).rotationEffect(.degrees(shown ? 0 : -25))
            }
            VStack(spacing: 6) {
                Text(!records.isEmpty ? (records.count == 1 ? L("Новый рекорд") : LF("Новых рекордов: {0}", "\(records.count)"))
                     : onlyDown ? L("Ранг понижен") : (anyDown ? L("Ранг изменился") : L("Новый ранг")))
                    .font(.system(size: 30, weight: .heavy)).foregroundStyle(Theme.text)
                Text(!records.isEmpty ? L("Ты сделал больше, чем когда-либо раньше")
                     : onlyDown ? L("После изменений в тренировках результат стал меньше") : (anyDown ? L("Где-то вырос, где-то стало меньше") : L("Ты поднялся на новую ступень")))
                    .font(F.sub).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            }
            .opacity(shown ? 1 : 0)
            VStack(spacing: 0) {
                ForEach(Array(records.enumerated()), id: \.element.id) { i, r in
                    if i > 0 { RowDivider(inset: 16) }
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name.loc).font(F.body.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                            Text(r.title).font(F.caption).foregroundStyle(Theme.text3)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(r.valueText).font(F.number(17)).foregroundStyle(Theme.text)
                            if let d = r.deltaText { Text(d).font(F.caption.weight(.bold)).foregroundStyle(Theme.accent) }
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .opacity(shown ? 1 : 0).offset(y: shown ? 0 : 14)
                    .animation(.spring(response: 0.5).delay(0.15 + Double(i) * 0.07), value: shown)
                }
            }
            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
            .opacity(records.isEmpty ? 0 : 1)
            .frame(height: records.isEmpty ? 0 : nil)
            if !rankUps.isEmpty {
                VStack(spacing: 12) { ForEach(rankUps) { RankUpRow(up: $0) } }
                    .padding(S.m)
                    .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
            }
            Spacer(minLength: 0)
            GradientButton(title: onlyDown ? L("Понятно") : L("Круто"), icon: "checkmark") { dismiss() }
        }
        .padding(S.page)
        .background(AppBackground())
        .presentationDetents([.large])
        .onAppear {
            UINotificationFeedbackGenerator().notificationOccurred(onlyDown ? .warning : .success)
            withAnimation(.spring(response: 0.55, dampingFraction: 0.62)) { shown = true }
        }
    }
}
