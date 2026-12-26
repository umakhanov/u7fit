import Foundation

// Pack sizes and «do the numbers agree». The same rules are on the website (app.js) and the server (foodcheck.py);
// shared cases: Tests/food_cases.json. No UI here.

enum FoodCheck {
    /// Pack size in grams (ml count as g): "500 г", "0,5 кг", "6 x 330 ml", "12 oz".
    static func pack(_ q: String?) -> (grams: Double, ml: Bool) {
        let t = (q ?? "").lowercased().replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "[×*х]", with: "x", options: .regularExpression)
        let pattern = #"(?:(\d+)\s*x\s*)?(\d+(?:\.\d+)?)\s*(kg|кг|g|gr|г|гр|грамм|ml|мл|cl|dl|l|л|fl\.? ?oz|oz|lbs?)(?![a-zа-я])"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return (0, false) }
        let found = re.matches(in: t, range: NSRange(t.startIndex..., in: t)).map { m -> (Double, Double, String) in
            func part(_ i: Int) -> String { Range(m.range(at: i), in: t).map { String(t[$0]) } ?? "" }
            return (Double(part(1)) ?? 1, Double(part(2)) ?? 0, part(3))
        }
        guard let hit = found.first(where: { !$0.2.contains("oz") && !$0.2.contains("lb") }) ?? found.first else { return (0, false) }
        let u = hit.2.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")
        let k: [String: Double] = ["kg": 1000, "кг": 1000, "l": 1000, "л": 1000, "cl": 10, "dl": 100, "floz": 29.57, "oz": 28.35, "lb": 453.6, "lbs": 453.6]
        return ((hit.0 * hit.1 * (k[u] ?? 1) * 10).rounded() / 10, ["ml", "мл", "cl", "dl", "l", "л", "floz"].contains(u))
    }

    enum Kind: String { case sum, empty, kj, high, more, less }
    struct Verdict: Equatable {
        var kind: Kind
        var fix: Double      // kcal to put instead, 0 — nothing to offer
        var expected: Double // kcal by protein, fat and carbs
    }

    /// 4×P + 9×F + 4×C against the kcal on the label, per 100 g.
    static func check(kcal: Double, protein p: Double, fat f: Double, carbs c: Double, fiber: Double = 0) -> Verdict? {
        let mac = p * 4 + f * 9 + c * 4, tol = max(mac * 0.2, 20), exp = (mac + 0.5).rounded(.down), kj = (kcal / 4.184 + 0.5).rounded(.down)
        if p + f + c > 101 { return Verdict(kind: .sum, fix: 0, expected: exp) }
        if kcal == 0 { return mac > 20 ? Verdict(kind: .empty, fix: exp, expected: exp) : nil }
        if mac > 5, kcal >= 100, kcal > mac + tol, abs(kcal / 4.184 - mac) <= max(mac * 0.12, 8) { return Verdict(kind: .kj, fix: kj, expected: exp) }
        if kcal > 902 { return Verdict(kind: .high, fix: kj, expected: exp) }
        if kcal > mac + tol { return Verdict(kind: .more, fix: mac > 5 ? exp : 0, expected: exp) }
        if kcal < mac - tol - fiber * 2.5 { return Verdict(kind: .less, fix: exp, expected: exp) }
        return nil
    }

    /// Grain, pasta and pulses are labelled dry. Returns how many times heavier they get when cooked, nil when it doesn't apply.
    static func dry(_ name: String, kcal: Double) -> Double? {
        let n = name.lowercased().replacingOccurrences(of: "ё", with: "е")
        guard kcal >= 280, kcal <= 400, !["готов", "варен", "отварн", "cooked", "boiled", "хлеб", "хлопья для", "чипс", "печен", "батон", "мюсли", "crisp", "bread", "cake", "хлебц", "снек", "лапша быстр"].contains(where: n.contains) else { return nil }
        if ["макарон", "спагетти", "паста", "лапша", "вермишель", "pasta", "spaghetti", "noodle"].contains(where: n.contains) { return 2.3 }
        if ["рис", "греч", "булгур", "киноа", "перлов", "пшен", "кускус", "rice", "buckwheat", "bulgur", "quinoa", "couscous"].contains(where: { w in n.split(whereSeparator: { !$0.isLetter }).contains { $0.hasPrefix(w) } }) { return 2.8 }
        if ["чечевиц", "фасол", "горох", "lentil", "chickpea", "beans"].contains(where: { w in n.split(whereSeparator: { !$0.isLetter }).contains { $0.hasPrefix(w) } }) { return 2.4 }
        if n.split(whereSeparator: { !$0.isLetter }).contains("нут") { return 2.4 }
        return nil
    }
}
