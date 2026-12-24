import Foundation

// Pure training logic (tested in Tests/main.swift, no UI).

enum TrainLogic {
    /// Which set comes after (ex, set). `now` = go straight to it, without a rest (superset partner).
    /// done[e][s] — finished sets, ss[e] — superset number of the exercise.
    static func next(done: [[Bool]], ss: [Int?], ex: Int, set: Int) -> (ex: Int, set: Int, now: Bool)? {
        guard done.indices.contains(ex) else { return nil }
        func open(_ e: Int, _ s: Int) -> Bool { done[e].indices.contains(s) && !done[e][s] }
        if let g = ss[ex] {
            let group = done.indices.filter { ss[$0] == g }
            for e in group where e > ex && open(e, set) { return (e, set, true) }
            for s in 0..<(group.map { done[$0].count }.max() ?? 0) {
                for e in group where open(e, s) { return (e, s, false) }
            }
        }
        for k in done.indices {
            let e = (ex + k) % done.count
            for s in done[e].indices where (k > 0 || s > set) && open(e, s) { return (e, s, false) }
        }
        for s in done[ex].indices where open(ex, s) { return (ex, s, false) }
        return nil
    }

    /// A superset is a run of neighbours with one number: a lone exercise isn't one.
    static func cleaned(_ ss: [Int?]) -> [Int?] {
        ss.indices.map { i in
            guard let g = ss[i] else { return nil }
            let l = i > 0 && ss[i - 1] == g, r = i + 1 < ss.count && ss[i + 1] == g
            return l || r ? g : nil
        }
    }

    /// Joins exercise i with the next one, or splits them.
    static func toggled(_ ss: [Int?], at i: Int) -> [Int?] {
        guard i + 1 < ss.count else { return ss }
        var out = ss
        let fresh = (ss.compactMap { $0 }.max() ?? 0) + 1
        if let g = ss[i], ss[i + 1] == g {
            var k = i + 1
            while k < ss.count, ss[k] == g { out[k] = fresh; k += 1 }
        } else {
            let g = ss[i] ?? ss[i + 1] ?? fresh, old = ss[i + 1]
            out[i] = g; out[i + 1] = g
            var k = i + 2
            while let o = old, k < ss.count, ss[k] == o { out[k] = g; k += 1 }
        }
        return cleaned(out)
    }

    static let plates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]

    /// Plates for one side of the bar; `left` — kilograms that can't be made up with these plates.
    static func plates(total: Double, bar: Double) -> (side: [Double], left: Double) {
        var r = (total - bar) / 2, out: [Double] = []
        guard r >= 0 else { return ([], total - bar) }
        for p in plates { while r >= p - 0.000001 { out.append(p); r -= p } }
        return (out, r < 0.001 ? 0 : r * 2)
    }

    /// Steps per second grow while the button is held.
    static func holdDelay(_ n: Int) -> Double { n < 6 ? 0.13 : (n < 16 ? 0.07 : 0.038) }
}
