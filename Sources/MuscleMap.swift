import SwiftUI

// MARK: - Per-muscle numbers (all from logged workouts)

struct MuscleStat {
    let group: MuscleGroup
    var setsWeek = 0.0
    var setsMonth = 0.0
    var last: Date? = nil
    var weekly: [Double] = Array(repeating: 0, count: 8)  // oldest → this week; helper muscles count part of a set
    var exercises: [String: Double] = [:]                 // name → sets in 30 days
    var sessions: [(date: Date, sets: Double)] = []       // last 5 days, for recovery

    /// Fatigue left from recent sessions, 0…1. A session's load grows with its sets (10 sets = full load),
    /// and a light session also wears off faster: recovery time = group time × (0.4 + 0.6 × load).
    /// So one exercise of 3 sets leaves the muscle "almost ready", a full 10-set session needs the whole 48–72 h.
    func fatigue(at t: Date = Date()) -> Double {
        var f = 0.0
        for s in sessions {
            let load = min(1, s.sets / 10)
            let span = group.recoveryHours * (0.4 + 0.6 * load)
            let h = t.timeIntervalSince(s.date) / 3600
            if h >= 0 { f += load * max(0, 1 - h / span) }
        }
        return min(1, f)
    }
    var recovery: Double { 1 - fatigue() }
    /// Hours until the muscle is back in the green (fatigue ≤ 20%).
    var hoursLeft: Double {
        guard fatigue() > 0.2 else { return 0 }
        for h in 1...120 where fatigue(at: Date().addingTimeInterval(Double(h) * 3600)) <= 0.2 { return Double(h) }
        return 120
    }
    static let ready = 0.8
}

/// Muscles an exercise works: main group 1.0, helpers 0.5 (calves, forearms, lower back 0.25).
/// Built from the exercise database (Resources/muscles.json); unknown names fall back to their main group.
enum Muscles {
    static let table: [String: [(MuscleGroup, Double)]] = {
        guard let url = Bundle.main.url(forResource: "muscles", withExtension: "json"), let d = try? Data(contentsOf: url),
              let raw = try? JSONSerialization.jsonObject(with: d) as? [String: [[Any]]] else { return [:] }
        return raw.mapValues { $0.compactMap { r in
            guard let g = r.first as? String, let m = MuscleGroup(rawValue: g), let w = (r.last as? NSNumber)?.doubleValue else { return nil }
            return (m, w)
        } }
    }()
    static func targets(_ name: String, custom: [LibExercise]) -> [(MuscleGroup, Double)] {
        let n = Lang.canon(name)
        if ExerciseLibrary.isStretch(n) { return [] }          // stretching rests muscles, it does not load them
        if let t = table[n], !t.isEmpty { return t }
        if let g = ExerciseLibrary.group(for: n, custom: custom) { return [(g, 1)] }
        return []
    }
}

enum MuscleStats {
    static let mapped: [MuscleGroup] = [.chest, .back, .shoulders, .biceps, .triceps, .forearms, .traps, .abs, .quads, .hamstrings, .glutes, .calves]

    static func compute(_ store: Store) -> [MuscleGroup: MuscleStat] {
        var out = Dictionary(uniqueKeysWithValues: mapped.map { ($0, MuscleStat(group: $0)) })
        let custom = store.db.customExercises ?? []
        let now = Date()
        let weekStart = now.adding(days: -6).startOfDay
        let monthStart = now.adding(days: -29).startOfDay
        for w in store.db.workouts {
            let age = now.timeIntervalSince(w.date) / 86400
            for ex in w.exercises {
                for (g, k) in Muscles.targets(ex.name, custom: custom) where out[g] != nil {
                    let n = Double(ex.sets.count) * k          // helper muscles get part of the sets
                    if n <= 0 { continue }
                    if w.date >= weekStart { out[g]!.setsWeek += n }
                    if w.date >= monthStart { out[g]!.setsMonth += n; out[g]!.exercises[Lang.canon(ex.name), default: 0] += n }
                    if k >= 0.5 && w.date > (out[g]!.last ?? .distantPast) { out[g]!.last = w.date }
                    if age < 5 { out[g]!.sessions.append((w.date, n)) }
                    let wk = Int(age / 7)
                    if wk >= 0 && wk < 8 { out[g]!.weekly[7 - wk] += n }
                }
            }
        }
        return out
    }
}

// MARK: - Map

enum MapMode: String, CaseIterable, Identifiable {
    case recovery, load, strength
    var id: String { rawValue }
    var title: String {
        switch self { case .recovery: return L("Восстановление"); case .load: return L("Нагрузка"); case .strength: return L("Сила") }
    }
}

struct BodyMapView: View {
    let mode: MapMode
    let stats: [MuscleGroup: MuscleStat]
    let ranks: [MuscleGroup: GroupRank]
    var selected: MuscleGroup? = nil
    let onTap: (MuscleGroup) -> Void

    func color(_ g: MuscleGroup) -> Color {
        let st = stats[g]
        switch mode {
        case .recovery:
            let r = st?.recovery ?? 1
            if st?.last == nil { return Theme.card2 }
            return r >= MuscleStat.ready ? Theme.good : r >= 0.5 ? Theme.fat : Theme.bad
        case .load:
            let n = st?.setsWeek ?? 0
            if n == 0 { return Theme.card2 }
            return Theme.accent.opacity(n >= 16 ? 1 : n >= 10 ? 0.78 : n >= 5 ? 0.55 : 0.32)
        case .strength:
            return ranks[g]?.tier.color ?? Theme.card2
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            side(BodyMap.front, L("спереди"))
            side(BodyMap.back, L("сзади"))
        }
    }

    private func side(_ shapes: [MapShape], _ label: String) -> some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let k = min(geo.size.width / BodyMap.width, geo.size.height / BodyMap.height)
                let dx = (geo.size.width - BodyMap.width * k) / 2
                ZStack(alignment: .topLeading) {
                    ForEach(Array(shapes.enumerated()), id: \.offset) { _, s in
                        let path = MapPath(shape: s, k: k, dx: dx)
                        if !s.muscle {
                            path.fill(LinearGradient(colors: [Theme.card2.opacity(0.9), Theme.card.opacity(0.9)], startPoint: .top, endPoint: .bottom))
                                .overlay(path.stroke(Theme.stroke, lineWidth: 1))
                        } else if let g = s.group {
                            muscle(path, fill: color(g), selected: selected == g)
                                .contentShape(path)
                                .onTapGesture { haptic(); onTap(g) }
                                .accessibilityElement()
                                .accessibilityLabel(g.title)
                                .accessibilityAddTraits(.isButton)
                        } else {
                            muscle(path, fill: Theme.card2.opacity(0.55), selected: false)
                        }
                    }
                }
            }
            .aspectRatio(BodyMap.width / BodyMap.height, contentMode: .fit)
            Text(label).font(F.caption).foregroundStyle(Theme.text3)
        }
        .frame(maxWidth: .infinity)
    }

    /// A muscle: colour, soft light from the top for volume, dark seam between muscles.
    private func muscle(_ path: MapPath, fill: Color, selected: Bool) -> some View {
        path.fill(fill)
            .overlay(path.fill(LinearGradient(stops: [.init(color: .white.opacity(0.22), location: 0), .init(color: .white.opacity(0), location: 0.55),
                                                     .init(color: .black.opacity(0.18), location: 1)], startPoint: .top, endPoint: .bottom)))
            .overlay(path.stroke(selected ? Theme.text : Theme.bg, style: StrokeStyle(lineWidth: selected ? 2 : 1.2, lineJoin: .round)))
    }
}

struct MapPath: Shape {
    let shape: MapShape
    let k: CGFloat
    let dx: CGFloat
    func path(in _: CGRect) -> Path {
        var p = Path()
        guard let f = shape.d.first, f.count >= 2 else { return p }
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * k + dx, y: y * k) }
        p.move(to: pt(f[0], f[1]))
        for c in shape.d.dropFirst() where c.count == 6 {
            p.addCurve(to: pt(c[4], c[5]), control1: pt(c[0], c[1]), control2: pt(c[2], c[3]))
        }
        p.closeSubpath()
        return p
    }
}

/// Card on the Workouts tab: the body map with three modes, tap a muscle for details.
struct MuscleMapCard: View {
    @EnvironmentObject var store: Store
    @State private var mode: MapMode = .recovery
    @State private var picked: MuscleGroup? = nil

    var body: some View {
        let stats = MuscleStats.compute(store)
        let report = Ranks.report(store: store)
        let ranks = Dictionary(uniqueKeysWithValues: report.groups.map { ($0.group, $0) })
        Card {
            VStack(alignment: .leading, spacing: S.m) {
                HStack {
                    Text(L("Карта мышц")).font(F.headline).foregroundStyle(Theme.text)
                    Spacer()
                }
                Picker("", selection: $mode) {
                    ForEach(MapMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                BodyMapView(mode: mode, stats: stats, ranks: ranks, onTap: { picked = $0 })
                    .frame(height: 360)
                legend(stats, report)
            }
        }
        .sheet(item: $picked) { g in
            MuscleDetailSheet(group: g, stat: stats[g] ?? MuscleStat(group: g), rank: ranks[g], experience: report.experience)
                .environmentObject(store)
        }
    }

    private func recoverySummary(tired: [MuscleGroup], almost: [MuscleGroup], anyReady: Bool) -> String {
        let names: ([MuscleGroup]) -> String = { $0.prefix(4).map { $0.title.lowercased() }.joined(separator: ", ") }
        if !tired.isEmpty { return L("Отдыхают: ") + names(tired) + "." }
        if !almost.isEmpty { return L("Почти восстановились: ") + names(almost) + L(". Лёгкая нагрузка на них — нормально.") }
        return anyReady ? L("Все мышцы восстановлены — можно тренировать любые.") : L("Отметь тренировку — карта покажет, какие мышцы отдыхают.")
    }

    @ViewBuilder
    private func legend(_ stats: [MuscleGroup: MuscleStat], _ report: RankReport) -> some View {
        switch mode {
        case .recovery:
            let ready = stats.values.filter { $0.last != nil && $0.recovery >= MuscleStat.ready }.map(\.group)
            let tired = stats.values.filter { $0.recovery < 0.5 }.sorted { $0.recovery < $1.recovery }.map(\.group)
            HStack(spacing: 14) { dot(Theme.good, L("готовы")); dot(Theme.fat, L("почти")); dot(Theme.bad, L("отдыхают")) }
            let almost = stats.values.filter { $0.last != nil && $0.recovery >= 0.5 && $0.recovery < MuscleStat.ready }.sorted { $0.recovery < $1.recovery }.map(\.group)
            Text(recoverySummary(tired: tired, almost: almost, anyReady: !ready.isEmpty))
                .font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
        case .load:
            let total = stats.values.reduce(0) { $0 + $1.setsWeek }
            let none = MuscleStats.mapped.filter { (stats[$0]?.setsWeek ?? 0) == 0 && $0 != .forearms && $0 != .traps }
            Text(LF("За 7 дней: {0} подходов.", "\(fmt(total))") + (none.isEmpty || total == 0 ? "" : L(" Не было: ") + none.prefix(4).map { $0.title.lowercased() }.joined(separator: ", ") + "."))
                .font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
        case .strength:
            Text(report.experience ? L("До 18 лет ранг мышцы растёт за выполненные подходы.")
                 : report.groups.isEmpty ? L("Ранги появятся после базовых упражнений: жим, присед, становая, подтягивания, отжимания и другие.")
                 : L("Цвет — ранг мышцы по нормативам. Серые — пока нет упражнений с нормативом."))
                .font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func dot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { Circle().fill(c).frame(width: 8, height: 8); Text(t).font(F.caption).foregroundStyle(Theme.text2) }
    }
}


// MARK: - Muscle detail

struct MuscleDetailSheet: View {
    @EnvironmentObject var store: Store
    let group: MuscleGroup
    let stat: MuscleStat
    let rank: GroupRank?
    let experience: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: S.m) {
                    HStack(spacing: 14) {
                        if let rank { RankEmblem(tier: rank.tier, size: 54) }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.title).font(F.title).foregroundStyle(Theme.text)
                            Text(rank.map { $0.tier.name } ?? (experience ? L("ещё нет подходов") : L("нет упражнений с нормативом")))
                                .font(F.sub.weight(.semibold)).foregroundStyle(rank?.tier.color ?? Theme.text3)
                        }
                    }
                    if let rank, rank.tier.index < Tier.max {
                        VStack(alignment: .leading, spacing: 6) {
                            RankBar(progress: rank.progress, color: rank.tier.color)
                            Text(LF("До {0} осталось {1}%", "\(Tier(index: rank.tier.index + 1).name)", "\(Int((1 - rank.progress) * 100))")).font(F.caption).foregroundStyle(Theme.text3)
                        }
                    }
                    HStack(spacing: 10) {
                        fact(L("7 дней"), LF("{0} подх.", "\(fmt(stat.setsWeek, 1))"))
                        fact(L("30 дней"), LF("{0} подх.", "\(fmt(stat.setsMonth, 1))"))
                        fact(L("Последняя"), stat.last.map { DF.dayTitle($0) } ?? "—")
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("Подходы по неделям")).font(F.headline).foregroundStyle(Theme.text)
                            WeekBars(values: stat.weekly)
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("Совет")).font(F.headline).foregroundStyle(Theme.text)
                            Text(advice).font(F.body).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                            Text(L("Восстановление — оценка по времени с последней тренировки, это не медицинское измерение."))
                                .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if !stat.exercises.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(L("Упражнения за 30 дней")).font(F.headline).foregroundStyle(Theme.text)
                                ForEach(stat.exercises.sorted { $0.value > $1.value }.prefix(8), id: \.key) { name, n in
                                    let er = rank?.exercises.first { $0.name == name }
                                    HStack(spacing: 10) {
                                        if let er { RankEmblem(tier: er.tier, size: 24) }
                                        Text(name.loc).font(F.body).foregroundStyle(Theme.text).lineLimit(1)
                                        Spacer()
                                        Text(LF("{0} подх.", "\(fmt(n, 1))") + (Muscles.targets(name, custom: store.db.customExercises ?? []).first?.0 == group ? "" : L(" · вспом.")))
                                            .font(F.sub).foregroundStyle(Theme.text2)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private var advice: String {
        if stat.last == nil { return L("Эту мышцу ты ещё не тренировал. Добавь одно упражнение на неё в ближайшую тренировку.") }
        if stat.recovery < MuscleStat.ready {
            let h = Int(stat.hoursLeft.rounded())
            return h < 1 ? L("Почти восстановилась — к следующей тренировке будет готова.") : LF("Ещё отдыхает, примерно {0} ч. Сегодня лучше нагрузить другие мышцы.", "\(h)")
        }
        if stat.setsWeek == 0 { return L("Восстановилась, а за неделю на неё не было ни одного подхода. Хорошее время её потренировать.") }
        return L("Восстановилась — можно тренировать.")
    }

    private func fact(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(t).font(F.caption).foregroundStyle(Theme.text3)
            Text(v).font(F.body.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
    }
}

struct WeekBars: View {
    let values: [Double]
    var body: some View {
        let mx = max(1, values.max() ?? 1)
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                VStack(spacing: 4) {
                    Text(v > 0 ? fmt(v) : "").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.text3)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(i == values.count - 1 ? Theme.accent : Theme.accent.opacity(0.4))
                        .frame(height: max(4, CGFloat(v) / CGFloat(mx) * 80))
                    Text(i == values.count - 1 ? L("эта") : "−\(values.count - 1 - i)").font(.system(size: 10)).foregroundStyle(Theme.text3)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 112)
    }
}
