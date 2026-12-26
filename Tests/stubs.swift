// Only for the command-line tests: the same cases and numbers as in Sources/Models.swift, without titles.
enum Sex: String, CaseIterable { case male, female }
enum Goal: String, CaseIterable { case lose, maintain, gain }
enum Activity: String, CaseIterable {
    case minimal, light, moderate, high, extreme
    var factor: Double { [1.2, 1.3, 1.4, 1.55, 1.7][Activity.allCases.firstIndex(of: self)!] }
}
