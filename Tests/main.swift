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
print("kcal: \(f.cases.count + f.names.count) checks, \(bad) failed")
exit(bad == 0 ? 0 : 1)
