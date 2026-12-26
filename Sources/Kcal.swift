import Foundation

/// Workout calories. One table (kcal.json) shared with the web app and the server; the same cases (Tests/kcal_cases.json)
/// are run against all three. Coefficients: kcal per kg per rep, from measured energy cost of resistance exercises
/// (PMC5524349) and of push-ups, squats and heel raises (PMC9042340).
struct KcalTable: Decodable {
    struct Rule: Decodable { var r: String?; var load: Double; var body: Double; var max: Double }
    var idle: Double, hold: Double, setMin: Double, warmMin: Double, maxReps: Double, maxHold: Double, maxMin: Double, dumbbellMax: Double
    var holds: [String], body: [String], gym: [String]
    /// Exact names: cardio kept in minutes (kcal per kg per minute), timed work and stretching (kcal per kg per second),
    /// and the rule number for names the patterns would read wrong.
    var mins: [String: Double], secs: [String: Double], pick: [String: Int]
    var bodyRe: String, holdRe: String, machineRe: String, pairRe: String, notPairRe: String
    var rules: [Rule]
    var dw: Rule, db: Rule
}

struct KcalSet { var reps: Double; var weight: Double }

final class KcalEngine {
    enum Mode: String { case weighted = "w", bodyweight = "b", hold = "h", minutes = "m" }
    struct Info { var mode: Mode; var pair: Bool; var rule: KcalTable.Rule?; var rate: Double? }

    let t: KcalTable
    private let holds: Set<String>, body: Set<String>, gym: Set<String>
    private let rules: [(NSRegularExpression, KcalTable.Rule)]
    private let bodyRe: NSRegularExpression, holdRe: NSRegularExpression, machineRe: NSRegularExpression
    private let pairRe: NSRegularExpression, notPairRe: NSRegularExpression
    private var memo: [String: Info] = [:]
    private let lock = NSLock()

    init(data: Data) throws {
        let t = try JSONDecoder().decode(KcalTable.self, from: data)
        func re(_ s: String) throws -> NSRegularExpression { try NSRegularExpression(pattern: s) }
        self.t = t
        holds = Set(t.holds); body = Set(t.body); gym = Set(t.gym)
        rules = try t.rules.map { (try re($0.r ?? "$^"), $0) }
        bodyRe = try re(t.bodyRe); holdRe = try re(t.holdRe); machineRe = try re(t.machineRe)
        pairRe = try re(t.pairRe); notPairRe = try re(t.notPairRe)
    }

    static func norm(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "ё", with: "е").components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// `name` must be the Russian (canonical) exercise name.
    func info(_ name: String) -> Info {
        let n = KcalEngine.norm(name)
        lock.lock(); defer { lock.unlock() }
        if let i = memo[n] { return i }
        func has(_ r: NSRegularExpression) -> Bool { r.firstMatch(in: n, range: NSRange(n.startIndex..., in: n)) != nil }
        let machine = has(machineRe), bd = has(bodyRe)
        let mode: Mode
        if t.mins[n] != nil { mode = .minutes }
        else if holds.contains(n) || t.secs[n] != nil { mode = .hold }
        else if body.contains(n) { mode = .bodyweight }
        else if gym.contains(n) || machine { mode = !bd || machine ? .weighted : .bodyweight }
        else if bd { mode = .bodyweight }
        else { mode = has(holdRe) ? .hold : .weighted }
        let i = Info(mode: mode, pair: has(pairRe) && !has(notPairRe), rule: t.pick[n].map { t.rules[$0] } ?? rules.first { has($0.0) }?.1, rate: t.mins[n] ?? t.secs[n])
        memo[n] = i
        return i
    }

    private func rule(_ i: Info, _ m: Mode) -> KcalTable.Rule { i.rule ?? (m == .bodyweight ? t.db : t.dw) }

    /// Heaviest believable value for the weight field (one dumbbell when there are two).
    func maxWeight(_ name: String, mode: Mode? = nil) -> Double {
        let i = info(name), m = mode ?? i.mode
        if m == .hold || m == .minutes { return 150 }
        let top = rule(i, m).max
        if m == .bodyweight { return min(top, 200) }
        return i.pair ? min(top / 2, t.dumbbellMax) : top
    }

    func setKcal(_ name: String, reps: Double, weight: Double, bodyWeight bw: Double, mode: Mode? = nil) -> Double {
        let i = info(name), m = mode ?? i.mode
        let w = min(max(weight, 0), maxWeight(name, mode: m))
        if m == .hold { return min(max(reps, 0), t.maxHold) * (i.mode == .hold ? i.rate ?? t.hold : t.hold) * (bw + w) }
        if m == .minutes { return min(max(reps, 0), t.maxMin) * (i.rate ?? 0.08) * (bw + w) }
        let r = rule(i, m)
        return min(max(reps, 0), t.maxReps) * max(0, r.body * bw + r.load * w * (m == .weighted && i.pair ? 2 : 1))
    }

    /// Lifting: 2 minutes a set plus the warm-up. Cardio: the minutes themselves. Timed work and stretching: their own time + 30 s.
    func workoutMinutes(_ exercises: [(name: String, reps: [Double])]) -> Double {
        var lift = 0.0, own = 0.0
        for e in exercises {
            let i = info(e.name)
            for r in e.reps {
                if i.mode == .minutes { own += r } else if i.rate != nil { own += r / 60 + 0.5 } else { lift += 1 }
            }
        }
        guard lift + own > 0 else { return 0 }
        return ((lift > 0 ? lift * t.setMin + t.warmMin : 0) + own + 0.5).rounded(.down)
    }

    /// Light activity between sets, above resting.
    func idle(bodyWeight bw: Double, minutes: Double) -> Double { t.idle * bw * minutes / 60 }

    /// Calories above rest: time between sets + the work of every set.
    func strength(_ exercises: [(name: String, sets: [KcalSet], mode: Mode?)], bodyWeight bw: Double, minutes: Double) -> Double {
        let work = exercises.reduce(0.0) { a, e in a + e.sets.reduce(0.0) { $0 + setKcal(e.name, reps: $1.reps, weight: $1.weight, bodyWeight: bw, mode: e.mode) } }
        return (idle(bodyWeight: bw, minutes: minutes) + work + 0.5).rounded(.down)
    }
}
