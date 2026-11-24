import SwiftUI

// MARK: - Languages
// All source strings are Russian. `L("…")` returns the text in the chosen language (or the Russian
// original when there is no translation yet). Exercise names are stored in Russian as the canonical
// form — `.loc` shows them translated, `Lang.canon` turns a translated name back for look-ups.

enum Lang {
    static let supported: [(code: String, name: String)] = [("ru", "Русский"), ("en", "English")]

    static var code: String = {
        if let saved = UserDefaults.standard.string(forKey: "flante.lang"), supported.contains(where: { $0.code == saved }) { return saved }
        // people who already use the app keep Russian until they switch it themselves
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if FileManager.default.fileExists(atPath: docs.appendingPathComponent("u7fit.json").path) { return "ru" }
        let device = String((Locale.preferredLanguages.first ?? "ru").prefix(2))
        return device == "ru" || device == "uk" || device == "be" || device == "kk" ? "ru" : (supported.contains { $0.code == device } ? device : "en")
    }() {
        didSet {
            UserDefaults.standard.set(code, forKey: "flante.lang")
            load()
        }
    }

    static var isRu: Bool { code == "ru" }
    static var locale: Locale { Locale(identifier: code == "ru" ? "ru_RU" : code) }
    /// Language name for the AI ("English"), so the coach and food recognition answer in it.
    static var aiName: String { code == "ru" ? "ru" : code }

    private(set) static var ui: [String: String] = [:]
    private(set) static var ex: [String: String] = [:]
    private(set) static var back: [String: String] = [:]   // translated exercise name (lowercased) -> Russian
    private static var loaded = ""

    static func load() {
        guard loaded != code else { return }
        loaded = code
        ui = [:]; ex = [:]
        if code != "ru",
           let url = Bundle.main.url(forResource: "l10n_\(code)", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: [String: String]] {
            ui = obj["ui"] ?? [:]
            ex = obj["ex"] ?? [:]
        }
        // names in every bundled language resolve back to the Russian original
        var b: [String: String] = [:]
        for l in supported where l.code != "ru" {
            if let url = Bundle.main.url(forResource: "l10n_\(l.code)", withExtension: "json"),
               let data = try? Data(contentsOf: url),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: [String: String]] {
                for (ru, tr) in obj["ex"] ?? [:] { b[tr.lowercased()] = ru }
            }
        }
        back = b
    }

    /// Russian (canonical) exercise name for anything the user or the coach typed.
    static func canon(_ name: String) -> String {
        if loaded.isEmpty { load() }
        return back[name.lowercased().trimmingCharacters(in: .whitespaces)] ?? name
    }
}

func L(_ s: String) -> String {
    if Lang.isRu { return s }
    Lang.load()
    return Lang.ui[s] ?? s
}

func LF(_ format: String, _ args: String...) -> String {
    var t = L(format)
    for (i, a) in args.enumerated() { t = t.replacingOccurrences(of: "{\(i)}", with: a) }
    return t
}

extension String {
    /// Exercise name in the app language.
    var loc: String {
        if Lang.isRu { return self }
        Lang.load()
        return Lang.ex[self] ?? Lang.ex[Lang.canon(self)] ?? self
    }
}

/// Language switch for the settings screen.
struct LanguagePicker: View {
    @ObservedObject var theme = ThemeSettings.shared
    var body: some View {
        Picker("Язык / Language", selection: Binding(get: { Lang.code }, set: { new in
            Lang.code = new
            theme.lang = new
        })) {
            ForEach(Lang.supported, id: \.code) { l in Text(l.name).tag(l.code) }
        }
    }
}
