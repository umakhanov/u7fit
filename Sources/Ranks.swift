import SwiftUI

// MARK: - Ladder

/// 22 steps: Bronze I…III, Silver, Gold, Platinum, Diamond, Elite, Master (I…III each), Legend.
struct Tier: Hashable, Comparable {
    let index: Int   // 0…21

    static let families = ["Bronze", "Silver", "Gold", "Platinum", "Diamond", "Elite", "Master", "Legend"]
    static let max = 21

    var family: Int { index >= 21 ? 7 : index / 3 }
    var division: Int { index >= 21 ? 0 : index % 3 + 1 }
    var name: String {
        index >= 21 ? "Legend" : Tier.families[family] + " " + ["I", "II", "III"][division - 1]
    }
    var familyName: String { Tier.families[family] }

    var color: Color {
        switch family {
        case 0: return Color(hex: 0xC4834F)
        case 1: return Color(hex: 0xB9C3CE)
        case 2: return Color(hex: 0xF2C14E)
        case 3: return Color(hex: 0x5ED6C8)
        case 4: return Color(hex: 0x6EA8FF)
        case 5: return Color(hex: 0xB07CFF)
        case 6: return Color(hex: 0xFF5C7C)
        default: return Color(hex: 0xB4F03C)
        }
    }
    static func < (a: Tier, b: Tier) -> Bool { a.index < b.index }

    /// Score scale 0…5 follows the five Strength Level anchors (Beginner 1, Novice 2, Intermediate 3, Advanced 4, Elite 5).
    /// Below Beginner: Bronze. Beginner→Novice: Silver. Novice→Intermediate: Gold. Intermediate→Advanced: Platinum.
    /// Advanced→Elite is split into Diamond, Elite and Master. At or above the Elite anchor: Legend.
    static func from(score s: Double) -> (Tier, Double) {
        if s >= 5 { return (Tier(index: 21), 1) }
        if s >= 4 { let x = (s - 4) * 9; return (Tier(index: 12 + Int(x)), x - floor(x)) }
        if s >= 1 { let x = (s - 1) * 3; return (Tier(index: 3 + Int(x)), x - floor(x)) }
        let x = Swift.max(0, s) * 3
        return (Tier(index: Int(x)), x - floor(x))
    }
    /// Lowest score of this tier.
    var floorScore: Double {
        if index >= 21 { return 5 }
        if index >= 12 { return 4 + Double(index - 12) / 9 }
        if index >= 3 { return 1 + Double(index - 3) / 3 }
        return Double(index) / 3
    }
}

// MARK: - Standards

/// Strength Level tables by bodyweight (see Resources/standards.json, source and access date inside).
enum Standards {
    struct Lift: Decodable { let m: [[Double]]; let f: [[Double]]; let unit: String; let per: String?; let src: String }
    struct File: Decodable { let source: String; let lifts: [String: Lift]; let exercises: [String: String] }

    static let file: File? = {
        guard let url = Bundle.main.url(forResource: "standards", withExtension: "json"),
              let d = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(File.self, from: d)
    }()

    static func lift(for name: String) -> (key: String, lift: Lift)? {
        guard let f = file, let k = f.exercises[Lang.canon(name)], let l = f.lifts[k] else { return nil }
        return (k, l)
    }

    /// [0, Beginner, Novice, Intermediate, Advanced, Elite] for a bodyweight, interpolated between table rows.
    static func anchors(_ l: Lift, female: Bool, bodyweight bw: Double) -> [Double] {
        let rows = female ? l.f : l.m
        guard let first = rows.first, let last = rows.last else { return [0, 0, 0, 0, 0, 0] }
        if bw <= first[0] { return [0] + Array(first[1...]) }
        if bw >= last[0] { return [0] + Array(last[1...]) }
        for i in 1..<rows.count where rows[i][0] >= bw {
            let a = rows[i - 1], b = rows[i], t = (bw - a[0]) / (b[0] - a[0])
            return [0] + (1...5).map { a[$0] + (b[$0] - a[$0]) * t }
        }
        return [0] + Array(last[1...])
    }

    static func score(_ x: Double, _ a: [Double]) -> Double {
        guard x > 0 else { return 0 }
        if x >= a[5] { return 5 }
        var k = 0
        for i in 0...4 where a[i] <= x { k = i }
        let span = a[k + 1] - a[k]
        return span > 0 ? Double(k) + (x - a[k]) / span : Double(k + 1)
    }

    static func value(atScore s: Double, _ a: [Double]) -> Double {
        let k = min(4, Int(s)), f = s - Double(k)
        return a[k] + (a[k + 1] - a[k]) * f
    }
}

// MARK: - Engine

struct ExerciseRank: Identifiable {
    var id: String { name }
    let name: String
    let group: MuscleGroup?
    let tier: Tier
    let progress: Double
    let score: Double
    let value: Double          // e1RM in kg, reps, or sessions (experience mode)
    let isReps: Bool
    let anchors: [Double]
    let nextValue: Double?     // what is needed for the next step
    let date: Date
}

struct GroupRank: Identifiable {
    var id: MuscleGroup { group }
    let group: MuscleGroup
    let tier: Tier
    let progress: Double
    let score: Double
    let exercises: [ExerciseRank]
}

struct RankHistoryItem: Identifiable { let id = UUID(); let date: Date; let from: Tier?; let to: Tier }

struct RankReport {
    let experience: Bool       // under 18: ranks grow with regular training, not with the weight on the bar
    let exercises: [ExerciseRank]
    let groups: [GroupRank]
    let overall: (tier: Tier, progress: Double, score: Double)?
    let history: [RankHistoryItem]
}

enum Ranks {
    static let levelNames = ["Beginner", "Novice", "Intermediate", "Advanced", "Elite"]

    /// Best result per ranked exercise from a list of workouts: e1RM for lifts, max clean reps for bodyweight.
    private static func bests(_ workouts: [Workout], custom: [LibExercise], bodyWeight bw: Double = 0) -> [String: (value: Double, date: Date)] {
        var out: [String: (Double, Date)] = [:]
        for w in workouts {
            for ex in w.exercises {
                let name = Lang.canon(ex.name)
                guard let (_, l) = Standards.lift(for: name) else { continue }
                let v: Double
                // weighted pull-ups / dips count as the clean reps they are worth
                if l.unit == "reps" { v = ex.sets.working.map { Strength.cleanRepsEquivalent(reps: $0.reps, extra: $0.weight, bodyWeight: bw) }.max() ?? 0 }
                else { v = Strength.bestE1RM(ex.sets.working) ?? 0 }
                if v > (out[name]?.0 ?? 0) { out[name] = (v, w.date) }
            }
        }
        return out.mapValues { (value: $0.0, date: $0.1) }
    }

    static func report(store: Store) -> RankReport {
        let custom = store.db.customExercises ?? []
        let workouts = store.db.workouts.sorted { $0.date < $1.date }
        let female = store.db.profile.sex == .female
        let bw = store.currentWeight
        if store.isTeen { return experience(workouts, custom: custom) }

        func exRanks(_ b: [String: (value: Double, date: Date)]) -> [ExerciseRank] {
            b.compactMap { name, r -> ExerciseRank? in
                guard let (_, l) = Standards.lift(for: name) else { return nil }
                let a = Standards.anchors(l, female: female, bodyweight: bw)
                let s = Standards.score(r.value, a)
                let (t, p) = Tier.from(score: s)
                let next = t.index < Tier.max ? Standards.value(atScore: Tier(index: t.index + 1).floorScore, a) : nil
                return ExerciseRank(name: name, group: ExerciseLibrary.group(for: name, custom: custom), tier: t, progress: p, score: s,
                                    value: r.value, isReps: l.unit == "reps", anchors: a, nextValue: next, date: r.date)
            }.sorted { $0.score > $1.score }
        }
        func groupsOf(_ ex: [ExerciseRank]) -> [GroupRank] {
            Dictionary(grouping: ex.filter { $0.group != nil }, by: { $0.group! }).map { g, list in
                let s = list.map(\.score).reduce(0, +) / Double(list.count)
                let (t, p) = Tier.from(score: s)
                return GroupRank(group: g, tier: t, progress: p, score: s, exercises: list)
            }.sorted { $0.score > $1.score }
        }
        func overallOf(_ g: [GroupRank]) -> (Tier, Double, Double)? {
            guard !g.isEmpty else { return nil }
            let s = g.map(\.score).reduce(0, +) / Double(g.count)
            let (t, p) = Tier.from(score: s)
            return (t, p, s)
        }

        let ex = exRanks(bests(workouts, custom: custom, bodyWeight: bw))
        let groups = groupsOf(ex)
        // history: replay workouts in order and note every change of the overall step
        var hist: [RankHistoryItem] = []
        var last: Tier? = nil
        var acc: [Workout] = []
        for w in workouts {
            acc.append(w)
            guard w.exercises.contains(where: { Standards.lift(for: $0.name) != nil }) else { continue }
            if let o = overallOf(groupsOf(exRanks(bests(acc, custom: custom, bodyWeight: bw)))), o.0 != last {
                hist.append(RankHistoryItem(date: w.date, from: last, to: o.0))
                last = o.0
            }
        }
        let o = overallOf(groups)
        return RankReport(experience: false, exercises: ex, groups: groups,
                          overall: o.map { (tier: $0.0, progress: $0.1, score: $0.2) }, history: hist.reversed())
    }

    /// Under 18: no comparison with adults' maxima. Each exercise climbs with sessions of it,
    /// a muscle group with completed sets, the overall rank with workouts.
    private static func experience(_ workouts: [Workout], custom: [LibExercise]) -> RankReport {
        var sessions: [String: (Int, Date)] = [:]     // exercise → sets done with it (all time), last date
        var sets: [MuscleGroup: Int] = [:]
        var hist: [RankHistoryItem] = []
        var last: Tier? = nil
        var count = 0
        for w in workouts where !w.exercises.isEmpty {
            count += 1
            for ex in w.exercises {
                let n = Lang.canon(ex.name)
                sessions[n] = ((sessions[n]?.0 ?? 0) + ex.sets.count, w.date)
                if let g = ExerciseLibrary.group(for: n, custom: custom), g != .cardio, !ExerciseLibrary.isStretch(n) { sets[g, default: 0] += ex.sets.count }
            }
            let t = Tier(index: min(Tier.max, count / 3))
            if t != last { hist.append(RankHistoryItem(date: w.date, from: last, to: t)); last = t }
        }
        func step(_ v: Double, per: Double) -> (Tier, Double, Double) {
            let x = v / per
            let i = min(Tier.max, Int(x))
            return (Tier(index: i), i >= Tier.max ? 1 : x - floor(x), x)
        }
        let ex = sessions.map { n, r -> ExerciseRank in
            // every set counts: a couple of extra sets move the bar, removing sets moves it back
            let (t, p, s) = step(Double(r.0), per: 6)
            return ExerciseRank(name: n, group: ExerciseLibrary.group(for: n, custom: custom), tier: t, progress: p, score: s, value: Double(r.0),
                                isReps: false, anchors: [], nextValue: t.index < Tier.max ? Double((t.index + 1) * 6) : nil, date: r.1)
        }.sorted { $0.score > $1.score }
        let groups = sets.map { g, n -> GroupRank in
            let (t, p, s) = step(Double(n), per: 12)
            return GroupRank(group: g, tier: t, progress: p, score: s, exercises: ex.filter { $0.group == g })
        }.sorted { $0.score > $1.score }
        let o = count > 0 ? step(Double(count), per: 3) : nil
        return RankReport(experience: true, exercises: ex, groups: groups, overall: o.map { (tier: $0.0, progress: $0.1, score: $0.2) }, history: hist.reversed())
    }

    struct RankUp: Identifiable, Hashable {
        var id: String { what }
        let what: String; let from: Tier; let to: Tier
        var isDown: Bool { to < from }
    }

    /// Every step that moved, up or down: overall, muscles, exercises. Used after saving or editing workouts.
    static func changes(before: RankReport, after: RankReport) -> [RankUp] {
        var out: [RankUp] = []
        if let a = after.overall?.tier, let b = before.overall?.tier, a != b { out.append(RankUp(what: L("Общий ранг"), from: b, to: a)) }
        let og = Dictionary(uniqueKeysWithValues: before.groups.map { ($0.group, $0.tier) })
        for g in after.groups { if let b = og[g.group], g.tier != b { out.append(RankUp(what: g.group.title, from: b, to: g.tier)) } }
        let old = Dictionary(uniqueKeysWithValues: before.exercises.map { ($0.name, $0.tier) })
        for e in after.exercises { if let b = old[e.name], e.tier != b { out.append(RankUp(what: e.name, from: b, to: e.tier)) } }
        return out.sorted { ($0.isDown ? 1 : 0) < ($1.isDown ? 1 : 0) }
    }

    /// Steps gained by saving a workout: overall and per exercise.
    static func ups(before: RankReport, after: RankReport) -> [RankUp] {
        var out: [RankUp] = []
        if let a = after.overall?.tier, let b = before.overall?.tier, a > b { out.append(RankUp(what: L("Общий ранг"), from: b, to: a)) }
        let old = Dictionary(uniqueKeysWithValues: before.exercises.map { ($0.name, $0.tier) })
        for e in after.exercises { if let b = old[e.name], e.tier > b { out.append(RankUp(what: e.name, from: b, to: e.tier)) } }
        return out
    }
}

/// Notices rank changes from any change to saved workouts (editing sets, weights, deleting) — not only from the timer.
final class RankWatcher {
    static let shared = RankWatcher()
    private var last: RankReport? = nil
    private var ids: Set<UUID> = []

    func prime(_ store: Store) { last = Ranks.report(store: store); ids = Set(store.db.workouts.map(\.id)) }
    func set(_ report: RankReport, store: Store) { last = report; ids = Set(store.db.workouts.map(\.id)) }

    /// Changes since the last look. A sync or a new login that swaps many workouts at once is not reported.
    func check(_ store: Store) -> [Ranks.RankUp] {
        let now = Ranks.report(store: store)
        let nowIDs = Set(store.db.workouts.map(\.id))
        defer { last = now; ids = nowIDs }
        guard let prev = last, ids.symmetricDifference(nowIDs).count <= 2 else { return [] }
        return Ranks.changes(before: prev, after: now)
    }
}

// MARK: - Emblem

/// Shield emblem: shape is the same for all, colour and ornaments change with the family, chevrons show the division.
struct RankEmblem: View {
    let tier: Tier
    var size: CGFloat = 56

    var body: some View {
        let c = tier.color
        ZStack {
            ShieldShape()
                .fill(LinearGradient(colors: [c.opacity(0.95), c.opacity(0.55)], startPoint: .top, endPoint: .bottom))
            ShieldShape()
                .stroke(Color.white.opacity(0.35), lineWidth: max(1, size * 0.025))
            ShieldShape()
                .inset(by: size * 0.1)
                .stroke(Color.black.opacity(0.22), lineWidth: max(1, size * 0.02))
            if tier.index >= 21 {
                Image(systemName: "crown.fill").font(.system(size: size * 0.36, weight: .black)).foregroundStyle(Color.black.opacity(0.72))
            } else {
                VStack(spacing: size * 0.03) {
                    ForEach(0..<tier.division, id: \.self) { _ in
                        Chevron().fill(Color.black.opacity(0.7)).frame(width: size * 0.42, height: size * 0.11)
                    }
                }
                .offset(y: size * 0.02)
                if tier.family >= 4 {   // Diamond and above get a star on top
                    Image(systemName: "star.fill").font(.system(size: size * 0.16, weight: .black)).foregroundStyle(Color.white.opacity(0.9))
                        .offset(y: -size * 0.32)
                }
            }
        }
        .frame(width: size, height: size * 1.1)
        .shadow(color: c.opacity(0.35), radius: size * 0.12, y: size * 0.04)
        .accessibilityLabel(tier.name)
    }
}

struct ShieldShape: InsettableShape {
    var ins: CGFloat = 0
    func inset(by amount: CGFloat) -> ShieldShape { var s = self; s.ins += amount; return s }
    func path(in r0: CGRect) -> Path {
        let r = r0.insetBy(dx: ins, dy: ins)
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.16))
        p.addCurve(to: CGPoint(x: r.midX, y: r.maxY), control1: CGPoint(x: r.maxX, y: r.minY + r.height * 0.66), control2: CGPoint(x: r.midX + r.width * 0.2, y: r.maxY - r.height * 0.08))
        p.addCurve(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.16), control1: CGPoint(x: r.midX - r.width * 0.2, y: r.maxY - r.height * 0.08), control2: CGPoint(x: r.minX, y: r.minY + r.height * 0.66))
        p.closeSubpath()
        return p
    }
}

struct Chevron: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY - r.height * 0.45))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.55))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.55))
        p.closeSubpath()
        return p
    }
}

struct RankBar: View {
    let progress: Double
    let color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.card2)
                Capsule().fill(color).frame(width: max(6, g.size.width * CGFloat(min(1, max(0, progress)))))
            }
        }
        .frame(height: 6)
    }
}
