import Foundation

// Pure maths of pulse, load and recovery. No UI, no storage: tested in Tests/main.swift,
// the website has the same functions in body.js; shared cases — Tests/body_cases.json.

enum BodyMath {
    /// A stretch of raised pulse: minutes of the day [start, end), mean share of the pulse reserve and peak pulse.
    struct Bout: Equatable {
        var start: Int
        var end: Int
        var load: Double
        var peak: Int
        var minutes: Int { end - start }
    }

    /// What the person says it was. Pulse alone can't tell heat, stress or lifting from running.
    enum Kind: String, CaseIterable {
        case cardio, strength, light, none
        /// share of the «running» cost of the same pulse
        var share: Double {
            switch self {
            case .cardio: return 1
            case .strength: return 0.4
            case .light: return 0.3
            case .none: return 0
            }
        }
    }
    static let unknownShare = 0.55

    static func reserve(_ bpm: Double, rest: Double, max top: Double) -> Double {
        Swift.max(0, Swift.min(1, (bpm - rest) / Swift.max(top - rest, 40)))
    }

    /// Ten-minute mean of the reserve; nil where less than 6 of the 10 minutes were recorded.
    static func smooth(_ mins: [Int], rest: Double, max top: Double) -> [Double?] {
        mins.indices.map { i in
            var s = 0.0, n = 0
            for k in Swift.max(0, i - 5)..<Swift.min(mins.count, i + 5) where mins[k] > 0 { s += reserve(Double(mins[k]), rest: rest, max: top); n += 1 }
            return n >= 6 ? s / Double(n) : nil
        }
    }

    static let boutLevel = 0.42, boutMinutes = 10, boutGap = 6

    /// Real efforts: the smoothed pulse stays above 42 % of the reserve for 10 minutes or more; pauses up to 6 minutes belong to it.
    static func bouts(_ mins: [Int], rest: Double, max top: Double) -> [Bout] {
        let s = smooth(mins, rest: rest, max: top)
        var runs: [(Int, Int)] = [], i = 0
        while i < s.count {
            guard let v = s[i], v >= boutLevel else { i += 1; continue }
            var j = i
            while j < s.count, let w = s[j], w >= boutLevel { j += 1 }
            if let l = runs.last, i - l.1 <= boutGap { runs[runs.count - 1].1 = j } else { runs.append((i, j)) }
            i = j
        }
        return runs.filter { $0.1 - $0.0 >= boutMinutes }.map { a, b in
            let v = mins[a..<b].filter { $0 > 0 }
            let load = v.isEmpty ? 0 : v.reduce(0.0) { $0 + reserve(Double($1), rest: rest, max: top) } / Double(v.count)
            return Bout(start: a, end: b, load: load, peak: v.max() ?? 0)
        }
    }

    /// Typical aerobic capacity when no watch measured it, ml/kg/min — on the careful side.
    static func typicalVO2(age: Int, male: Bool) -> Double {
        let base = male ? 45.0 : 38.0
        return Swift.max(male ? 26 : 22, base - Swift.max(0, Double(age) - 25) * 0.35)
    }

    /// Kilocalories above rest: share of pulse reserve ≈ share of oxygen reserve, 5 kcal per litre of oxygen.
    static func boutKcal(minutes: Double, load: Double, weight: Double, vo2: Double, kind: Kind?) -> Double {
        load * (vo2 - 3.5) * weight / 1000 * 5 * minutes * (kind?.share ?? unknownShare)
    }

    /// Honest spread of the estimate.
    static func spread(_ kind: Kind?) -> Double {
        switch kind {
        case .cardio?: return 0.2
        case .strength?: return 0.3
        case .light?: return 0.35
        case Kind.none?: return 0
        case nil: return 0.45
        }
    }

    /// Banister load: only pulse above 40 % of the reserve counts, sitting in the heat doesn't.
    static func trimp(_ mins: [Int], rest: Double, max top: Double, male: Bool) -> Double {
        mins.reduce(0.0) { t, v in
            guard v > 0 else { return t }
            let r = reserve(Double(v), rest: rest, max: top)
            return r < 0.4 ? t : t + r * (male ? 0.64 * exp(1.92 * r) : 0.86 * exp(1.67 * r))
        }
    }

    static func strain(trimp: Double) -> Double { (100 * (1 - exp(-trimp / 150))).rounded() }

    struct Base { var mean: Double; var sd: Double; var n: Int }
    static func base(_ v: [Double]) -> Base? {
        guard !v.isEmpty else { return nil }
        let m = v.reduce(0, +) / Double(v.count)
        return Base(mean: m, sd: (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count)).squareRoot(), n: v.count)
    }

    static let nightsNeeded = 4, nightsGood = 14

    /// 1–99: tonight against the person's own last 30 nights. Each part is «how many usual swings away from normal».
    static func recovery(rest: Double, restBase: Base?, hrv: Double?, hrvBase: Base?, resp: Double?, respBase: Base?,
                         sleepMin: Double?, needMin: Double) -> Double? {
        guard let rb = restBase, rb.n >= nightsNeeded else { return nil }
        func z(_ v: Double, _ b: Base, _ floor: Double) -> Double { Swift.max(-2.5, Swift.min(2.5, (v - b.mean) / Swift.max(b.sd, floor))) }
        var s = 62 - 9 * z(rest, rb, 2)
        if let h = hrv, let b = hrvBase, b.n >= nightsNeeded { s += 11 * z(h, b, b.mean * 0.1) }
        if let r = resp, let b = respBase, b.n >= nightsNeeded { s -= 5 * Swift.max(0, z(r, b, 0.5)) }
        if let m = sleepMin, needMin > 0 {
            let q = m / needMin
            s += Swift.max(-25, Swift.min(8, (q - 0.9) * 60))
            if q < 0.8 { s = Swift.min(s, 75) }
        }
        return Swift.max(1, Swift.min(99, s.rounded()))
    }

    /// Median of the beat-to-beat variability inside the sleep window; needs half an hour of values.
    static func nightHRV(_ v: [Int]) -> Double? {
        let s = v.filter { $0 > 0 }.sorted()
        guard s.count >= 30 else { return nil }
        return s.count % 2 == 1 ? Double(s[s.count / 2]) : Double(s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    /// Runs of recorded minutes, so that a chart breaks where there is no data.
    static func runs(_ mins: [Int], maxGap: Int = 3) -> [ClosedRange<Int>] {
        var out: [ClosedRange<Int>] = [], a: Int? = nil, last = 0
        for i in mins.indices where mins[i] > 0 {
            if let s = a { if i - last > maxGap { out.append(s...last); a = i } } else { a = i }
            last = i
        }
        if let s = a { out.append(s...last) }
        return out
    }

    /// Nearest recorded minute to the finger, not further than `within`.
    static func nearest(_ mins: [Int], to i: Int, within: Int = 8) -> Int? {
        for d in 0...within {
            if mins.indices.contains(i - d), mins[i - d] > 0 { return i - d }
            if mins.indices.contains(i + d), mins[i + d] > 0 { return i + d }
        }
        return nil
    }

    /// Zone 0 (below 50 % of the reserve) … 5.
    static func zone(_ bpm: Double, rest: Double, max top: Double) -> Int {
        let r = reserve(bpm, rest: rest, max: top)
        return r < 0.5 ? 0 : Swift.min(5, Int((r - 0.5) * 10 + 1e-9) + 1)
    }

    /// Everyday burn from the diary: eaten minus what went into the change of weight (7700 kcal ≈ 1 kg).
    /// Needs 14 full days of food and weights at least 10 days apart.
    static func realTDEE(eaten: [Double], firstKg: Double, lastKg: Double, days: Double) -> Double? {
        guard eaten.count >= 14, days >= 10 else { return nil }
        let v = eaten.reduce(0, +) / Double(eaten.count) - (lastKg - firstKg) * 7700 / days
        return v > 800 && v < 6000 ? v.rounded() : nil
    }
}
