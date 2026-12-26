import Foundation
// Run in CI: swiftc Sources/Kcal.swift Tests/main.swift && ./kcaltest Resources/kcal.json Tests/kcal_cases.json
struct S: Decodable { var reps: Double; var weight: Double }
struct E: Decodable { var name: String; var sets: [S] }
struct C: Decodable { var bw: Double; var min: Double; var ex: [E]; var kcal: Double }
enum V: Decodable {
    case s(String), b(Bool), d(Double)
    init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        if let x = try? c.decode(Bool.self) { self = .b(x) } else if let x = try? c.decode(Double.self) { self = .d(x) } else { self = .s(try c.decode(String.self)) }
    }
}
struct F: Decodable { var cases: [C]; var names: [String: [V]] }
let a = CommandLine.arguments
let k = try KcalEngine(data: Data(contentsOf: URL(fileURLWithPath: a[1])))
let f = try JSONDecoder().decode(F.self, from: Data(contentsOf: URL(fileURLWithPath: a[2])))
var bad = 0
for c in f.cases {
    let v = k.strength(c.ex.map { ($0.name, $0.sets.map { KcalSet(reps: $0.reps, weight: $0.weight) }, nil) }, bodyWeight: c.bw, minutes: c.min)
    if v != c.kcal { bad += 1; print("FAIL", c.ex[0].name, v, c.kcal) }
}
for (n, v) in f.names {
    let i = k.info(n)
    if case .s(let m) = v[0], case .b(let p) = v[1], case .d(let x) = v[2], i.mode.rawValue == m, i.pair == p, k.maxWeight(n) == x { continue }
    bad += 1; print("FAIL", n, i, k.maxWeight(n), v)
}
// ---- superset order, plates
var logic = 0
func ok(_ t: String, _ c: Bool) { logic += 1; if !c { bad += 1; print("FAIL", t) } }
let N: Int? = nil
var n = TrainLogic.next(done: [[true, false], [false, false]], ss: [1, 1], ex: 0, set: 0)
ok("partner at once", n?.ex == 1 && n?.set == 0 && n?.now == true)
n = TrainLogic.next(done: [[true, false], [true, false]], ss: [1, 1], ex: 1, set: 0)
ok("rest after the round", n?.ex == 0 && n?.set == 1 && n?.now == false)
n = TrainLogic.next(done: [[true, true], [true, true], [false]], ss: [1, 1, N], ex: 1, set: 1)
ok("leaves the superset", n?.ex == 2 && n?.set == 0 && n?.now == false)
n = TrainLogic.next(done: [[true, false], [false]], ss: [N, N], ex: 0, set: 0)
ok("plain order", n?.ex == 0 && n?.set == 1)
ok("finished", TrainLogic.next(done: [[true]], ss: [N], ex: 0, set: 0) == nil)
ok("earlier skipped set", TrainLogic.next(done: [[false, true]], ss: [N], ex: 0, set: 1)?.set == 0)
ok("join", TrainLogic.toggled([N, N, N], at: 0) == [1, 1, N])
ok("grow", TrainLogic.toggled([1, 1, N], at: 1) == [1, 1, 1])
ok("split", TrainLogic.toggled([1, 1, N], at: 0) == [N, N, N])
ok("split middle", TrainLogic.toggled([1, 1, 1, 1], at: 1) == [1, 1, 2, 2])
let p1 = TrainLogic.plates(total: 100, bar: 20)
ok("plates 100", p1.side == [25, 15] && p1.left == 0)
ok("plates 62.5", TrainLogic.plates(total: 62.5, bar: 20).side == [20, 1.25])
ok("plates left", abs(TrainLogic.plates(total: 61, bar: 20).left - 1) < 0.01)
ok("lighter than the bar", TrainLogic.plates(total: 10, bar: 20).left < 0)
// ---- pack sizes and label checks (shared with the website and the server)
if a.count > 3, let o = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: a[3]))) as? [String: [[Any]]] {
    func d(_ x: Any) -> Double { (x as? NSNumber)?.doubleValue ?? 0 }
    for r in o["pack"] ?? [] {
        let v = FoodCheck.pack(r[0] as? String)
        ok("pack \(r[0]) \(v)", abs(v.grams - d(r[1])) < 0.11 && v.ml == (d(r[2]) == 1))
    }
    for r in o["food"] ?? [] {
        let v = FoodCheck.check(kcal: d(r[0]), protein: d(r[1]), fat: d(r[2]), carbs: d(r[3]), fiber: d(r[4]))
        ok("food \(r) \(String(describing: v))", v?.kind.rawValue == (r[5] as? String) && (v?.fix ?? 0) == d(r[6]))
    }
}
// ---- pulse maths (shared with the website)
struct BCase: Decodable {
    struct B: Decodable { var start: Int; var end: Int; var load: Double; var peak: Int }
    struct D: Decodable { var name: String; var mins: [Int]; var rest: Double; var top: Double; var bouts: [B]; var trimpM: Double; var trimpF: Double; var runs: [[Int]]; var zones: [Int] }
    struct K: Decodable { var min: Double; var load: Double; var w: Double; var vo2: Double; var kind: String?; var kcal: Double }
    struct Base: Decodable { var mean: Double; var sd: Double; var n: Int; var b: BodyMath.Base { BodyMath.Base(mean: mean, sd: sd, n: n) } }
    struct R: Decodable { var rest: Double; var restBase: Base; var hrv: Double?; var hrvBase: Base; var resp: Double; var respBase: Base; var sleepMin: Double?; var needMin: Double; var out: Double }
    var days: [D]; var kcal: [K]; var recovery: [R]
}
if a.count > 4 {
    let c = try JSONDecoder().decode(BCase.self, from: Data(contentsOf: URL(fileURLWithPath: a[4])))
    for d in c.days {
        let b = BodyMath.bouts(d.mins, rest: d.rest, max: d.top)
        ok("bouts \(d.name)", b.count == d.bouts.count && zip(b, d.bouts).allSatisfy { $0.start == $1.start && $0.end == $1.end && $0.peak == $1.peak && abs($0.load - $1.load) < 1e-6 })
        ok("trimp \(d.name)", abs(BodyMath.trimp(d.mins, rest: d.rest, max: d.top, male: true) - d.trimpM) < 1e-6 && abs(BodyMath.trimp(d.mins, rest: d.rest, max: d.top, male: false) - d.trimpF) < 1e-6)
        ok("runs \(d.name)", BodyMath.runs(d.mins).map { [$0.lowerBound, $0.upperBound] } == d.runs)
        ok("zones \(d.name)", [60, 121, 122.5, 136, 150, 163, 177, 189, 220].map { BodyMath.zone($0, rest: d.rest, max: d.top) } == d.zones)
    }
    for k in c.kcal { ok("bout kcal", abs(BodyMath.boutKcal(minutes: k.min, load: k.load, weight: k.w, vo2: k.vo2, kind: k.kind.flatMap { BodyMath.Kind(rawValue: $0) }) - k.kcal) < 1e-6) }
    for r in c.recovery { ok("recovery \(r)", BodyMath.recovery(rest: r.rest, restBase: r.restBase.b, hrv: r.hrv, hrvBase: r.hrvBase.b, resp: r.resp, respBase: r.respBase.b, sleepMin: r.sleepMin, needMin: r.needMin) == r.out) }
    ok("nearest", BodyMath.nearest([0, 0, 70, 0, 0, 0, 80], to: 4) == 2 || BodyMath.nearest([0, 0, 70, 0, 0, 0, 80], to: 4) == 6)
    ok("hrv median", BodyMath.nightHRV(Array(repeating: 60, count: 40) + [400, 0, 0]) == 60 && BodyMath.nightHRV([60, 60]) == nil)
    ok("real tdee", BodyMath.realTDEE(eaten: Array(repeating: 2200, count: 14), firstKg: 71, lastKg: 70, days: 14) == 2750 && BodyMath.realTDEE(eaten: [2200], firstKg: 71, lastKg: 70, days: 14) == nil)
}
for r in (try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: a[3]))) as! [String: Any])["dry"] as? [[Any]] ?? [] {
    let v = FoodCheck.dry(r[0] as! String, kcal: (r[1] as! NSNumber).doubleValue), want = (r[2] as? NSNumber)?.doubleValue
    ok("dry \(r) → \(String(describing: v))", v == want)
}
// ---- calories and macros agree for all kinds of people
var people = 0, worst = 0.0
for sex in Sex.allCases { for goal in Goal.allCases { for act in Activity.allCases { for age in [13, 15, 17, 18, 25, 40, 66, 80] { for h in stride(from: 145.0, through: 205, by: 10) { for w in stride(from: 40.0, through: 160, by: 8) { for trains in [true, false] {
    people += 1
    let k = Nutrition.calories(weight: w, height: h, age: age, sex: sex, activity: act, goal: goal)
    let m = Nutrition.macros(kcal: k, weight: w, height: h, age: age, goal: goal, trains: trains)
    let d = abs(m.protein * 4 + m.fat * 9 + m.carbs * 4 - k)
    worst = max(worst, d)
    let floor: Double = age < 18 ? (sex == .male ? 1900 : 1700) : (sex == .male ? 1500 : 1200)
    if d > 4 || k < floor || m.protein < 0 || m.fat < 0 || m.carbs < 0 { ok("macros \(sex) \(goal) \(act) \(age) \(h) \(w) \(k) \(m)", false) }
} } } } } } }
ok("macros for \(people) people", worst <= 4)
print("people: \(people), largest gap \(worst) kcal")
print("logic: \(logic) checks")
print("kcal: \(f.cases.count + f.names.count) checks, \(bad) failed")
exit(bad == 0 ? 0 : 1)
