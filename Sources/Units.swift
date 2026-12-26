import SwiftUI

// Body weight, height and distance in the units people use at home. Everything is stored in kg, cm and km.
// Barbell weights stay in kg: plates, steps and records are built on them.

enum Units {
    static var imperial = UserDefaults.standard.object(forKey: "flante.imperial") as? Bool ?? (Locale.current.measurementSystem == .us) {
        didSet { UserDefaults.standard.set(imperial, forKey: "flante.imperial") }
    }
    static let lb = 2.2046226218
    static var weightUnit: String { imperial ? L("фунтов") : L("кг") }
    static func w(_ kg: Double) -> Double { imperial ? kg * lb : kg }
    static func kg(_ v: Double) -> Double { imperial ? v / lb : v }
    static func weight(_ kg: Double, _ digits: Int = 1) -> String { fmt(w(kg), digits) + " " + weightUnit }
    static func height(_ cm: Double) -> String {
        guard imperial else { return LF("{0} см", fmt(cm)) }
        let i = Int((cm / 2.54).rounded())
        return "\(i / 12)′ \(i % 12)″"
    }
    static func distance(_ km: Double, _ digits: Int = 1) -> String { imperial ? LF("{0} мили", fmt(km * 0.621371, digits)) : LF("{0} км", fmt(km, digits)) }
    static func weight(_ b: Binding<Double>) -> Binding<Double> {
        Binding(get: { imperial ? (w(b.wrappedValue) * 10).rounded() / 10 : b.wrappedValue }, set: { b.wrappedValue = kg($0) })
    }
    static func length(_ b: Binding<Double>) -> Binding<Double> {
        Binding(get: { imperial ? (b.wrappedValue / 2.54 * 2).rounded() / 2 : b.wrappedValue }, set: { b.wrappedValue = imperial ? $0 * 2.54 : $0 })
    }
    static var lengthUnit: String { imperial ? L("дюймов") : L("см") }
}
