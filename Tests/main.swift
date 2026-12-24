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
print("logic: \(logic) checks")
print("kcal: \(f.cases.count + f.names.count) checks, \(bad) failed")
exit(bad == 0 ? 0 : 1)
