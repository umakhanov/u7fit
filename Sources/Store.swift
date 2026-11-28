import Foundation
import SwiftUI

struct DB: Codable {
    var profile = Profile()
    var onboarded = false
    var foods: [FoodEntry] = []
    var library: [FoodItem] = []
    var workouts: [Workout] = []
    var weights: [WeightEntry] = []
    var water: [WaterEntry] = []
    var scans: [ScannedProduct]? = nil
    var steps: [String: Double]? = nil
    var posts: [JournalPost]? = nil
    var customExercises: [LibExercise]? = nil
    var pledges: [String: Bool]? = nil
    var flags: [String]? = nil
    var hr: [String: HRDay]? = nil
    var activeKcal: [String: Double]? = nil   // active energy per day from Apple Health (watch, ring)
}

enum BarcodeLookup {
    case found(ScannedProduct)
    case notFound(String)
}

enum SyncStatus: Equatable {
    case idle, syncing
    case ok(Date)
    case error(String)
}

struct APIError: LocalizedError {
    var message: String
    var errorDescription: String? { message }
}

final class Store: ObservableObject {
    @Published var db: DB {
        didSet {
            dayCache = nil
            save()
            if !applyingRemote {
                dirty = true
                schedulePush()
            }
        }
    }

    // MARK: - Sync / account

    static let api = URL(string: "https://umkh7.com/fit-api")!
    private let defaults = UserDefaults.standard

    @Published var token: String? = UserDefaults.standard.string(forKey: "u7fit.token") {
        didSet { defaults.set(token, forKey: "u7fit.token") }
    }
    @Published var login: String = UserDefaults.standard.string(forKey: "u7fit.login") ?? "" {
        didSet { defaults.set(login, forKey: "u7fit.login") }
    }
    @Published var syncStatus: SyncStatus = .idle

    private var applyingRemote = false
    private var pushWork: DispatchWorkItem?
    private var lastServerUpdated: Double {
        get { defaults.double(forKey: "u7fit.serverUpdated") }
        set { defaults.set(newValue, forKey: "u7fit.serverUpdated") }
    }
    private var dirty: Bool {
        get { defaults.bool(forKey: "u7fit.dirty") }
        set { defaults.set(newValue, forKey: "u7fit.dirty") }
    }

    private func request(_ path: String, method: String = "GET", body: Data? = nil,
                         timeout: TimeInterval = 20) async throws -> [String: Any] {
        var req = URLRequest(url: Store.api.appendingPathComponent(path))
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        req.setValue("ios/\(v)/\(Lang.code)", forHTTPHeaderField: "X-Flante")
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = body
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if code == 401 && path != "login" {
            await MainActor.run { self.token = nil }
            throw APIError(message: L("Сессия истекла, войди снова"))
        }
        guard (200..<300).contains(code) else {
            throw APIError(message: json["error"] as? String ?? LF("Ошибка сервера ({0})", "\(code)"))
        }
        return json
    }

    @MainActor
    func signIn(login: String, password: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["login": login, "password": password])
        let json: [String: Any]
        do {
            json = try await request("login", method: "POST", body: body)
        } catch let e as APIError {
            throw e
        } catch {
            throw APIError(message: L("Нет связи с сервером"))
        }
        guard let t = json["token"] as? String else { throw APIError(message: L("Ошибка входа")) }
        token = t
        self.login = json["login"] as? String ?? login
        lastServerUpdated = 0
        // Новый вход: берём данные с сервера, если они там есть
        let remote = try? await request("data")
        if let remote, let payload = remote["data"], !(payload is NSNull),
           let data = try? JSONSerialization.data(withJSONObject: payload),
           let decoded = try? JSONDecoder().decode(DB.self, from: data) {
            applyRemote(decoded, updated: remote["updated"] as? Double ?? 0)
        } else {
            dirty = true
            await push()
        }
    }

    @MainActor
    func signOut() async {
        pushWork?.cancel()
        if dirty { await push() }
        _ = try? await request("logout", method: "POST", body: Data("{}".utf8))
        token = nil
        lastServerUpdated = 0
        dirty = false
        applyingRemote = true
        db = DB()
        applyingRemote = false
        syncStatus = .idle
    }

    @MainActor
    private func applyRemote(_ remote: DB, updated: Double) {
        applyingRemote = true
        db = remote
        applyingRemote = false
        lastServerUpdated = updated
        dirty = false
        syncStatus = .ok(Date())
        migrateKcalIfNeeded()
    }

    /// One-time: recount calories of earlier set-based workouts with the weight-aware formula (6.8).
    /// Workouts where the person typed time/kcal by hand are left alone.
    @MainActor
    func migrateKcalIfNeeded() {
        guard !(db.flags ?? []).contains("kcal2") else { return }
        var list = db.workouts
        for i in list.indices {
            let w = list[i]
            guard w.manual != true, w.type == .strength || w.type == .other, w.setsCount > 0 else { continue }
            let minutes = w.timed == true ? w.durationMin : estimateMinutes(w.exercises)
            list[i].durationMin = minutes
            list[i].calories = estimateCalories(type: w.type, minutes: minutes, exercises: w.exercises)
            list[i].netKcal = true
        }
        db.workouts = list
        db.flags = (db.flags ?? []) + ["kcal2"]
    }

    private func schedulePush() {
        guard token != nil else { return }
        pushWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { await self?.push() }
        }
        pushWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    @MainActor
    func push() async {
        guard token != nil else { return }
        syncStatus = .syncing
        do {
            let encoded = try JSONEncoder().encode(db)
            let obj = try JSONSerialization.jsonObject(with: encoded)
            let body = try JSONSerialization.data(withJSONObject: ["data": obj])
            let json = try await request("data", method: "POST", body: body)
            lastServerUpdated = json["updated"] as? Double ?? Date().timeIntervalSince1970
            dirty = false
            syncStatus = .ok(Date())
            migrateKcalIfNeeded()   // local data is now the latest; recount once if it never was
        } catch {
            syncStatus = .error((error as? APIError)?.message ?? L("Нет сети — сохраню позже"))
        }
    }

    @MainActor
    func pull() async {
        guard token != nil else { return }
        if dirty { await push(); return }
        do {
            let json = try await request("data")
            let updated = json["updated"] as? Double ?? 0
            if let payload = json["data"], !(payload is NSNull) {
                if updated > lastServerUpdated + 0.001,
                   let data = try? JSONSerialization.data(withJSONObject: payload),
                   let decoded = try? JSONDecoder().decode(DB.self, from: data) {
                    applyRemote(decoded, updated: updated)
                } else {
                    syncStatus = .ok(Date())
                }
            } else {
                dirty = true
                await push()
            }
        } catch {
            syncStatus = .error((error as? APIError)?.message ?? L("Нет сети"))
        }
    }

    @MainActor
    func syncNow() async {
        if dirty { await push() } else { await pull() }
    }

    private static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("u7fit.json")
    }

    init() {
        if let data = try? Data(contentsOf: Store.fileURL),
           let decoded = try? JSONDecoder().decode(DB.self, from: data) {
            db = decoded
        } else {
            db = DB()
        }
    }

    // Writing the whole database is expensive — wait until edits settle.
    private var saveWork: DispatchWorkItem?
    private func save() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let snapshot = self?.db else { return }
            DispatchQueue.global(qos: .utility).async {
                if let data = try? JSONEncoder().encode(snapshot) {
                    try? data.write(to: Store.fileURL, options: .atomic)
                }
            }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    /// Flush pending save right away (app going to background).
    func saveNow() {
        saveWork?.cancel()
        let snapshot = db
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: Store.fileURL, options: .atomic)
        }
    }

    // Per-day index of food entries, rebuilt once after each change instead of on every render.
    private var dayCache: [String: [FoodEntry]]? = nil
    private var foodsByDay: [String: [FoodEntry]] {
        if let c = dayCache { return c }
        var d: [String: [FoodEntry]] = [:]
        for e in db.foods { d[Store.dayKey.string(from: e.date), default: []].append(e) }
        for k in d.keys { d[k]!.sort { $0.date < $1.date } }
        dayCache = d
        return d
    }

    // MARK: - Body metrics

    var sortedWeights: [WeightEntry] { db.weights.sorted { $0.date < $1.date } }
    var currentWeight: Double { sortedWeights.last?.kg ?? 70 }
    var startWeight: Double { sortedWeights.first?.kg ?? currentWeight }

    var age: Int {
        max(10, Calendar.current.component(.year, from: Date()) - db.profile.birthYear)
    }

    var bmr: Double { Nutrition.bmr(weight: currentWeight, height: db.profile.heightCm, age: age, sex: db.profile.sex) }

    /// Maintenance calories for everyday life (no workouts): NASEM 2023 for teens, Mifflin × activity for adults.
    var tdee: Double {
        let p = db.profile
        return isTeen ? Nutrition.teenEER(weight: currentWeight, height: p.heightCm, age: age, sex: p.sex, activity: p.activity)
                      : bmr * p.activity.factor
    }

    /// Calculated target, before any manual changes.
    var autoKcal: Double {
        let p = db.profile
        return Nutrition.calories(weight: currentWeight, height: p.heightCm, age: age, sex: p.sex, activity: p.activity, goal: p.goal)
    }

    /// Manual input: adults may set any number (they only get a warning); under 18 not below resting metabolism.
    var minKcal: Double { isTeen ? (bmr / 10).rounded() * 10 : 0 }
    var warnKcal: Double { isTeen ? minKcal : (db.profile.sex == .male ? 1500 : 1200) }

    private var ownProtein: Double? { let v = db.profile.customProtein ?? 0; return v > 0 ? v : nil }
    private var ownFat: Double? { let v = db.profile.customFat ?? 0; return v > 0 ? v : nil }
    private var ownCarbs: Double? { let v = db.profile.customCarbs ?? 0; return v > 0 ? v : nil }
    var hasOwnTargets: Bool { db.profile.customKcal > 0 || ownProtein != nil || ownFat != nil || ownCarbs != nil }

    /// What the person typed in (own calories, or all three macros), before the safety floor.
    var requestedKcal: Double? {
        if db.profile.customKcal > 0 { return db.profile.customKcal }
        if let p = ownProtein, let f = ownFat, let c = ownCarbs { return ((p * 4 + f * 9 + c * 4) / 10).rounded() * 10 }
        return nil
    }
    var ownKcalTooLow: Bool { (requestedKcal ?? warnKcal) < warnKcal }

    var calorieGoal: Double {
        if let r = requestedKcal { return max(minKcal, r) }
        return autoKcal
    }

    var isTeen: Bool { age < 18 }

    /// Trains regularly: picked training days, or 3+ workouts in the last two weeks.
    var trainsRegularly: Bool {
        if (db.profile.trainingDays?.count ?? 0) >= 2 { return true }
        let from = Date().adding(days: -14)
        return db.workouts.filter { $0.date >= from }.count >= 3
    }

    private var autoMacros: (protein: Double, fat: Double, carbs: Double) {
        Nutrition.macros(kcal: calorieGoal, weight: currentWeight, height: db.profile.heightCm, age: age, goal: db.profile.goal, trains: trainsRegularly)
    }
    var proteinGoal: Double { ownProtein ?? autoMacros.protein }
    var fatGoal: Double { ownFat ?? autoMacros.fat }
    var carbsGoal: Double {
        if let v = ownCarbs { return v }
        if ownProtein == nil && ownFat == nil { return autoMacros.carbs }
        return max(0, ((calorieGoal - proteinGoal * 4 - fatGoal * 9) / 4).rounded())
    }

    func resetOwnTargets() {
        db.profile.customKcal = 0
        db.profile.customProtein = nil
        db.profile.customFat = nil
        db.profile.customCarbs = nil
    }

    var bmi: Double {
        let h = db.profile.heightCm / 100
        guard h > 0 else { return 0 }
        return currentWeight / (h * h)
    }

    var bmiCategory: (String, Color) {
        switch bmi {
        case ..<18.5: return (L("Недовес"), Theme.water)
        case 18.5..<25: return (L("Норма"), Theme.good)
        case 25..<30: return (L("Избыточный"), Theme.fat)
        default: return (L("Ожирение"), Theme.bad)
        }
    }

    // MARK: - Food

    func entries(on day: Date) -> [FoodEntry] {
        foodsByDay[Store.dayKey.string(from: day)] ?? []
    }

    func entries(on day: Date, meal: MealType) -> [FoodEntry] {
        entries(on: day).filter { $0.meal == meal }
    }

    func totals(on day: Date) -> Macros {
        entries(on: day).reduce(into: Macros()) { m, e in
            m.kcal += e.kcal; m.protein += e.protein; m.fat += e.fat; m.carbs += e.carbs
            m.sugar += e.sugar; m.fiber += e.fiber; m.salt += e.salt
        }
    }

    func addFood(_ item: FoodItem, grams: Double, meal: MealType, day: Date) {
        let date = combine(day: day)
        db.foods.append(FoodEntry(date: date, meal: meal, name: item.name, grams: grams,
                                  kcal100: item.kcal, p100: item.protein, f100: item.fat, c100: item.carbs,
                                  sugar100: item.sugar, fiber100: item.fiber, salt100: item.salt,
                                  satFat100: item.satFat, brand: item.brand, barcode: item.barcode))
    }

    /// Adds copies of entries to any day/meal (originals stay where they are).
    func copyEntries(_ items: [FoodEntry], to day: Date, meal: MealType, factor: Double = 1) {
        let date = combine(day: day)
        db.foods.append(contentsOf: items.map { e in
            var c = e
            c.id = UUID()
            c.date = date
            c.meal = meal
            c.grams = (e.grams * factor * 10).rounded() / 10
            return c
        })
    }

    /// Saves an eaten entry as «my dish» so it can be added again in one tap.
    func saveEntryAsDish(_ e: FoodEntry) {
        saveToLibrary(FoodItem(name: e.name, kcal: e.kcal100, protein: e.p100, fat: e.f100, carbs: e.c100,
                               defaultGrams: e.grams, sugar: e.sugar100, fiber: e.fiber100, salt: e.salt100,
                               satFat: e.satFat100, brand: e.brand, barcode: e.barcode))
    }

    func removeFromLibrary(_ item: FoodItem) {
        db.library.removeAll { $0.id == item.id }
    }

    /// Copies yesterday's entries of a meal into the given day.
    func copyMeal(_ meal: MealType, from source: Date, to day: Date) {
        let items = entries(on: source, meal: meal)
        guard !items.isEmpty else { return }
        let date = combine(day: day)
        var copies: [FoodEntry] = []
        for e in items {
            var c = e
            c.id = UUID()
            c.date = date
            copies.append(c)
        }
        db.foods.append(contentsOf: copies)
    }

    // MARK: - Barcodes

    func rememberScan(_ p: ScannedProduct) {
        var list = db.scans ?? []
        list.removeAll { $0.code == p.code }
        list.insert(p, at: 0)
        db.scans = Array(list.prefix(40))
    }

    @MainActor
    func lookupBarcode(_ code: String) async throws -> BarcodeLookup {
        // old AI guesses for packaged goods are not trusted any more
        if let list = db.scans, list.contains(where: { ($0.source ?? "").contains(L("оценке ИИ")) }) {
            db.scans = list.filter { !($0.source ?? "").contains(L("оценке ИИ")) }
        }
        if let local = db.scans?.first(where: { $0.code == code }), local.complete == true {
            rememberScan(local)
            return .found(local)
        }
        let json: [String: Any]
        do {
            json = try await request("barcode/\(code)")
        } catch let e as APIError {
            throw e
        } catch {
            throw APIError(message: L("Нет интернета — проверь связь и попробуй снова"))
        }
        if json["found"] as? Bool == true, let p = json["product"],
           let data = try? JSONSerialization.data(withJSONObject: p),
           let product = try? JSONDecoder().decode(ScannedProduct.self, from: data) {
            if product.complete == true { rememberScan(product) }
            return .found(product)
        }
        return .notFound(code)
    }

    // MARK: - Flags, pledges, history

    func hasFlag(_ f: String) -> Bool { (db.flags ?? []).contains(f) }
    func setFlag(_ f: String) {
        guard !hasFlag(f) else { return }
        db.flags = (db.flags ?? []) + [f]
    }

    static func weekKey(_ d: Date = Date()) -> String {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        return "\(cal.component(.yearForWeekOfYear, from: d))-W\(cal.component(.weekOfYear, from: d))"
    }

    var pledgedThisWeek: Bool { db.pledges?[Store.weekKey()] == true }
    func pledge(_ on: Bool) {
        var p = db.pledges ?? [:]
        p[Store.weekKey()] = on
        db.pledges = p
    }

    /// Sets from the most recent time this exercise was done (to prefill a new workout).
    func lastSets(for name: String) -> [WorkoutSet]? {
        let n = name.lowercased()
        for w in db.workouts.sorted(by: { $0.date > $1.date }) {
            if let ex = w.exercises.first(where: { $0.name.lowercased() == n }), !ex.sets.isEmpty {
                return ex.sets.map { WorkoutSet(reps: $0.reps, weight: $0.weight) }
            }
        }
        return nil
    }

    // MARK: - Journal & photos

    var sortedPosts: [JournalPost] { (db.posts ?? []).sorted { $0.date > $1.date } }

    func addPost(_ p: JournalPost) {
        var list = db.posts ?? []
        list.append(p)
        db.posts = list
    }

    func deletePost(_ id: UUID) { db.posts?.removeAll { $0.id == id } }

    /// Uploads a JPEG to the server and returns its public URL.
    @MainActor
    func uploadPhoto(_ jpeg: Data) async throws -> String {
        let body = try JSONSerialization.data(withJSONObject: ["image": jpeg.base64EncodedString()])
        let json: [String: Any]
        do {
            json = try await request("photo", method: "POST", body: body, timeout: 60)
        } catch let e as APIError {
            throw e
        } catch {
            throw APIError(message: L("Не удалось загрузить фото"))
        }
        guard let url = json["url"] as? String else { throw APIError(message: L("Не удалось загрузить фото")) }
        return url
    }

    /// Days (start of day) on which at least one workout was logged.
    var workoutDays: Set<Date> { Set(db.workouts.map { $0.date.startOfDay }) }

    /// Personal records: heaviest set for lifts; for pull-ups/push-ups the heaviest extra weight,
    /// or the most reps if done with body weight only; for holds the longest hold.
    struct Record { var name: String; var weight: Double; var reps: Double; var date: Date; var mode: SetMode
        var text: String {
            switch mode {
            case .weighted: return LF("{0} кг × {1}", "\(fmt(weight, 1))", "\(fmt(reps))")
            case .bodyweight: return weight > 0 ? LF("+{0} кг × {1}", "\(fmt(weight, 1))", "\(fmt(reps))") : LF("{0} раз", "\(fmt(reps))")
            case .hold: return weight > 0 ? LF("{0} сек · +{1} кг", "\(fmt(reps))", "\(fmt(weight, 1))") : LF("{0} сек", "\(fmt(reps))")
            }
        }
    }

    var records: [Record] {
        var best: [String: Record] = [:]
        let custom = db.customExercises ?? []
        func better(_ a: Record, than b: Record) -> Bool {
            switch a.mode {
            case .weighted: return a.weight > b.weight || (a.weight == b.weight && a.reps > b.reps)
            case .bodyweight, .hold:
                if a.weight != b.weight { return a.weight > b.weight }
                return a.reps > b.reps
            }
        }
        for w in db.workouts {
            for ex in w.exercises {
                let key = ex.name.lowercased().trimmingCharacters(in: .whitespaces)
                guard !key.isEmpty else { continue }
                let mode = SetMode.of(ex.name, custom: custom)
                for s in ex.sets where (mode == .weighted ? s.weight > 0 : s.reps > 0) {
                    let r = Record(name: ex.name, weight: s.weight, reps: s.reps, date: w.date, mode: mode)
                    if let cur = best[key], !better(r, than: cur) { continue }
                    best[key] = r
                }
            }
        }
        // lifts first (heaviest on top), then bodyweight records
        return best.values.sorted {
            if ($0.mode == .weighted) != ($1.mode == .weighted) { return $0.mode == .weighted }
            return $0.mode == .weighted ? $0.weight > $1.weight : ($0.weight, $0.reps) > ($1.weight, $1.reps)
        }
    }

    /// Average weekly weight change over the last 30 days (kg/week).
    var weeklyPace: Double? {
        let w = sortedWeights
        guard let last = w.last else { return nil }
        let from = last.date.adding(days: -30)
        guard let first = w.first(where: { $0.date >= from }), first.id != last.id else { return nil }
        let days = last.date.timeIntervalSince(first.date) / 86400
        guard days >= 3 else { return nil }
        return (last.kg - first.kg) / days * 7
    }

    // MARK: - AI

    @MainActor
    func askCoach(_ history: [CoachMessage]) async throws -> CoachResponseDTO {
        let msgs = history.suffix(14).map { m -> [String: String] in
            var text = m.text
            if let plan = m.plan { text += L("\n[План: ") + plan.asText + "]" }
            if let w = m.workout {   // give the model the parsed workout so it can extend it
                let ex = w.exercises.map { e in "\(e.name): " + e.sets.map { LF("{0}×{1}кг", "\(fmtPlain($0.reps))", "\(fmtPlain($0.weight))") }.joined(separator: ", ") }
                text += LF("\n[Разобрано: {0}, {1} мин, {2} ккал; ", "\(w.type.rawValue)", "\(fmtPlain(w.durationMin))", "\(fmtPlain(w.calories))") + ex.joined(separator: "; ") + "]"
            }
            return ["role": m.role, "content": text]
        }
        let p = db.profile
        let profile: [String: Any] = ["weight": currentWeight, "height": p.heightCm, "age": age,
                                      "sex": p.sex.rawValue, "goal": p.goal.rawValue]
        let body = try JSONSerialization.data(withJSONObject: ["messages": msgs, "profile": profile, "lang": Lang.aiName])
        let json: [String: Any]
        do {
            json = try await request("ai/coach", method: "POST", body: body, timeout: 170)
        } catch let e as APIError {
            throw e
        } catch {
            throw APIError(message: L("Нет связи с сервером — попробуй ещё раз"))
        }
        let data = try JSONSerialization.data(withJSONObject: json)
        guard let dto = try? JSONDecoder().decode(CoachResponseDTO.self, from: data) else {
            throw APIError(message: L("Не получилось разобрать ответ тренера"))
        }
        return dto
    }

    @MainActor
    func recognizeFood(text: String, imageJPEG: Data?) async throws -> AIResult {
        var payload: [String: Any] = ["text": text, "lang": Lang.aiName]
        if let imageJPEG { payload["image"] = imageJPEG.base64EncodedString() }
        let body = try JSONSerialization.data(withJSONObject: payload)
        let json: [String: Any]
        do {
            json = try await request("ai/food", method: "POST", body: body, timeout: 75)
        } catch let e as APIError {
            throw e
        } catch {
            throw APIError(message: L("Нет связи с сервером — попробуй ещё раз"))
        }
        let data = try JSONSerialization.data(withJSONObject: json)
        guard let dto = try? JSONDecoder().decode(AIResultDTO.self, from: data) else {
            throw APIError(message: L("Не получилось разобрать ответ ИИ"))
        }
        return AIResult(items: dto.items.map { AIItem(dto: $0) }, note: dto.note ?? "")
    }

    struct LabelData { var name = "", brand = ""; var kcal = 0.0, protein = 0.0, fat = 0.0, satFat = 0.0, carbs = 0.0, sugar = 0.0, fiber = 0.0, salt = 0.0, pack = 0.0, serving = 0.0 }

    /// Reads a nutrition label / package photo with the AI.
    @MainActor
    func readLabel(imageJPEG: Data) async throws -> LabelData {
        let body = try JSONSerialization.data(withJSONObject: ["image": imageJPEG.base64EncodedString()])
        let json: [String: Any]
        do {
            json = try await request("ai/label", method: "POST", body: body, timeout: 60)
        } catch let e as APIError {
            throw e
        } catch {
            throw APIError(message: L("Нет связи с сервером — попробуй ещё раз"))
        }
        func d(_ k: String) -> Double { (json[k] as? NSNumber)?.doubleValue ?? 0 }
        return LabelData(name: json["name"] as? String ?? "", brand: json["brand"] as? String ?? "",
                         kcal: d("kcal"), protein: d("protein"), fat: d("fat"), satFat: d("satFat"), carbs: d("carbs"),
                         sugar: d("sugar"), fiber: d("fiber"), salt: d("salt"), pack: d("pack"), serving: d("serving"))
    }

    /// Saves a product the user filled in by hand to the shared barcode base (and locally).
    @MainActor
    func saveBarcodeProduct(_ p: ScannedProduct) async {
        var product = p
        product.complete = true
        if product.source == nil || product.source == "UPCitemdb" { product.source = L("Моя база") }
        rememberScan(product)
        if let data = try? JSONEncoder().encode(product) {
            _ = try? await request("barcode", method: "POST", body: data)
        }
    }

    func saveToLibrary(_ item: FoodItem) {
        if let i = db.library.firstIndex(where: { $0.name.lowercased() == item.name.lowercased() }) {
            db.library[i] = item
        } else {
            db.library.insert(item, at: 0)
        }
    }

    func deleteFood(_ id: UUID) { db.foods.removeAll { $0.id == id } }

    func restoreFood(_ e: FoodEntry) { db.foods.append(e) }

    func updateFood(_ e: FoodEntry) {
        if let i = db.foods.firstIndex(where: { $0.id == e.id }) { db.foods[i] = e }
    }

    var recentFoods: [FoodItem] {
        var seen = Set<String>()
        var out: [FoodItem] = []
        for e in db.foods.sorted(by: { $0.date > $1.date }) {
            let key = e.name.lowercased()
            if seen.contains(key) { continue }
            seen.insert(key)
            out.append(FoodItem(name: e.name, kcal: e.kcal100, protein: e.p100, fat: e.f100, carbs: e.c100, defaultGrams: e.grams))
            if out.count >= 8 { break }
        }
        return out
    }

    // MARK: - Workouts

    func workouts(on day: Date) -> [Workout] {
        db.workouts.filter { $0.date.isSameDay(day) }.sorted { $0.date < $1.date }
    }

    /// Extra calories burned on top of normal life: workouts (net, without resting burn) + steps above the usual.
    func burned(on day: Date) -> Double {
        let w = workouts(on: day).reduce(0.0) { sum, x in
            // workouts saved before 3.8 stored gross MET kcal — take the resting part out
            let net = (x.manual == true || x.netKcal == true) ? x.calories : x.calories * max(0, x.type.met - 1) / x.type.met
            return sum + net
        }
        // a pulse band worn most of the day measures activity better than steps and estimates
        if let h = hrActiveKcal(on: day) { return max(h, w).rounded() }
        // a watch or ring in Apple Health: its active energy, minus the everyday walking the lifestyle level already covers
        if db.profile.countSteps != false, let a = db.activeKcal?[Store.dayKey.string(from: day)], a > 0 {
            let everyday = db.profile.activity.baseSteps * currentWeight * 0.0004
            return max(a - everyday, w).rounded()
        }
        return (w + (db.profile.countSteps != false ? stepsKcal(on: day) : 0)).rounded()
    }

    /// Plain words under «Сожжено»: what was counted, and why few steps show 0.
    func burnedNote(on day: Date) -> String? {
        var parts: [String] = []
        let b = burned(on: day)
        if b > 0 {
            parts.append(LF("Сожжено сверх обычного дня: {0} ккал, к норме добавлено {1} — расход всегда считается с запасом, поэтому не всё.", "\(fmt(b))", "\(fmt(bonus(on: day)))"))
        }
        if db.profile.countSteps != false, hrActiveKcal(on: day) == nil {
            let st = steps(on: day), base = db.profile.activity.baseSteps
            if st > 0 && st < base {
                parts.append(LF("Шаги: {0} из {1} обычных — они уже учтены в норме. Сверх этого каждая тысяча шагов добавит ≈{2} ккал.", "\(fmt(st))", "\(fmt(base))", "\(fmt(currentWeight * 0.4))"))
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// Earlier sessions of one exercise, newest first.
    func history(for name: String, limit: Int = 5) -> [(date: Date, sets: [WorkoutSet])] {
        let n = name.lowercased().trimmingCharacters(in: .whitespaces)
        var out: [(Date, [WorkoutSet])] = []
        for w in db.workouts.sorted(by: { $0.date > $1.date }) {
            for ex in w.exercises where ex.name.lowercased().trimmingCharacters(in: .whitespaces) == n && !ex.sets.isEmpty {
                out.append((w.date, ex.sets))
            }
            if out.count >= limit { break }
        }
        return Array(out.prefix(limit)).map { (date: $0.0, sets: $0.1) }
    }

    /// Share of burned calories added to today's allowance. When losing weight only half —
    /// trackers overestimate burn, and eating it all back removes the deficit.
    var eatBackShare: Double {
        switch db.profile.goal {
        case .lose: return 0.5
        case .maintain: return 0.8
        case .gain: return 0.7
        }
    }

    /// Part of extra activity added to the day, never more than a quarter of the target —
    /// so one long workout does not turn the norm into a huge number.
    func bonus(on day: Date) -> Double { min(burned(on: day) * eatBackShare, calorieGoal * 0.25).rounded() }

    func setActiveKcal(_ byDay: [String: Double]) {
        var all = db.activeKcal ?? [:]
        for (k, v) in byDay where v > 0 { all[k] = v.rounded() }
        if all.count > 60 { for k in all.keys.sorted().dropLast(60) { all[k] = nil } }
        if all != (db.activeKcal ?? [:]) { db.activeKcal = all }
    }
    static func activeDayKey(_ d: Date) -> String { dayKey.string(from: d) }

    /// What you may eat today: goal + part of extra activity.
    func allowance(on day: Date) -> Double { calorieGoal + bonus(on: day) }

    // MARK: - Steps

    private static let dayKey: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    var stepsGoal: Double { max(1000, db.profile.stepsGoal ?? 10000) }

    func steps(on day: Date) -> Double { db.steps?[Store.dayKey.string(from: day)] ?? 0 }

    /// Steps above the usual for your lifestyle × body weight × 0.0004 kcal (net walking cost).
    func stepsKcal(on day: Date) -> Double {
        (max(0, steps(on: day) - db.profile.activity.baseSteps) * currentWeight * 0.0004).rounded()
    }

    func setSteps(_ value: Double, for day: Date) {
        let key = Store.dayKey.string(from: day)
        let old = db.steps?[key] ?? 0
        guard value > old || (old - value) > 500 else { return }   // only grow (or real correction)
        if old > 0 && abs(value - old) < 80 && Calendar.current.isDateInToday(day) { return }  // throttle live updates
        var dict = db.steps ?? [:]
        dict[key] = value
        db.steps = dict
    }

    func upsertWorkout(_ input: Workout) {
        var w = input
        if w.manual != true && (abs(w.calories - estimateCalories(type: w.type, minutes: w.durationMin, exercises: w.exercises)) < 2 || abs(w.calories - estimateCalories(type: w.type, minutes: w.durationMin)) < 2) { w.netKcal = true }
        if let i = db.workouts.firstIndex(where: { $0.id == w.id }) {
            db.workouts[i] = w
        } else {
            db.workouts.append(w)
        }
    }

    func deleteWorkout(_ id: UUID) { db.workouts.removeAll { $0.id == id } }

    /// Calories above resting.
    /// Cardio, yoga, sports: MET × body weight × time.
    /// Strength with sets: light activity between sets (2 MET above rest × time) plus the work itself —
    /// every kilogram lifted per rep costs ≈0.0088 kcal (bar travel ~0.45 m at ~12% muscle efficiency,
    /// including the anaerobic part and recovery breathing; lab studies show total cost rises in a
    /// straight line with work done). Bodyweight moves count the share of body weight you lift.
    func estimateCalories(type: WorkoutType, minutes: Double, exercises: [ExerciseEntry] = []) -> Double {
        let bw = currentWeight
        let hasSets = exercises.contains { !$0.sets.isEmpty }
        guard hasSets, type == .strength || type == .other else {
            return (max(0, type.met - 1) * bw * minutes / 60).rounded()
        }
        let custom = db.customExercises ?? []
        let base = 2.0 * bw * minutes / 60
        let work = exercises.reduce(0.0) { $0 + Store.workKcal($1, bodyWeight: bw, custom: custom) }
        return (base + work).rounded()
    }

    static let kcalPerKgRep = 0.0088

    static func workKcal(_ ex: ExerciseEntry, bodyWeight bw: Double, custom: [LibExercise] = []) -> Double {
        let mode = SetMode.of(ex.name, custom: custom)
        let rom = rangeFactor(ex.name)
        let share = bodyShare(ex.name)
        let hands: Double = mode == .weighted && SetMode.dumbbellPair(ex.name) ? 2 : 1   // weight field = one dumbbell
        return ex.sets.reduce(0.0) { sum, s in
            let reps = min(max(s.reps, 0), 100)
            switch mode {
            case .weighted:
                return sum + min(max(s.weight, 0), 400) * hands * reps * kcalPerKgRep * rom
            case .bodyweight:
                return sum + (bw * share + min(max(s.weight, 0), 200)) * reps * kcalPerKgRep * rom
            case .hold:
                // holding still costs about half of moving the same load; ~3 s ≈ one rep
                return sum + (bw * 0.6 + min(max(s.weight, 0), 200)) * (min(reps, 600) / 3) * kcalPerKgRep * 0.5
            }
        }
    }

    /// How far the weight travels compared with a typical lift.
    static func rangeFactor(_ name: String) -> Double {
        let n = name.lowercased()
        if [L("носк"), L("шраг"), L("запяст"), L("удержан")].contains(where: { n.contains($0) }) { return 0.3 }
        if [L("присед"), L("станов"), L("жим ног"), L("выпад"), L("румын"), L("трастер"), L("мах гир"), L("махи гир"), L("выход"), L("прыж"), L("берпи")].contains(where: { n.contains($0) }) { return 1.2 }
        return 1.0
    }

    /// Share of body weight actually lifted in bodyweight moves.
    static func bodyShare(_ name: String) -> Double {
        let n = name.lowercased()
        func has(_ k: [String]) -> Bool { k.contains { n.contains($0) } }
        if has([L("подъём ног"), L("подъем ног"), L("колен"), L("скруч"), L("пресс"), L("ножниц"), L("велосипед"), L("складной"), L("дворник"), L("уголок"), L("мёртв"), L("мертв"), L("подъём корпуса"), L("подъем корпуса"), L("супермен")]) { return 0.3 }
        if has([L("отжим")]) {
            if has([L("колен"), L("упором на скамью"), L("от скамьи")]) { return 0.5 }
            if has([L("стойке"), L("стойка")]) { return 0.95 }
            if has([L("брусь"), L("турник"), L("корейск")]) { return 0.9 }
            if has([L("возвыш")]) { return 0.75 }
            return 0.65
        }
        if has([L("подтяг")]) { return has([L("австрал"), L("резинк"), L("негатив"), L("гравитрон")]) ? 0.6 : 0.95 }
        if has([L("выход"), L("переворот"), L("разгибом"), L("солнышко"), L("лазан")]) { return 1.0 }
        if has([L("брусья")]) { return 0.9 }
        if has([L("присед"), L("выпад"), L("пистолет"), L("зашаг"), L("сплит")]) { return 0.75 }
        if has([L("мост"), L("подъём таза"), L("подъем таза"), L("гидрант"), L("махи ног")]) { return 0.5 }
        if has([L("носк")]) { return 0.9 }
        if has([L("прыж"), L("берпи"), L("выпрыг"), L("скалолаз"), L("джампинг"), L("звёздн"), L("звездн")]) { return 0.8 }
        return 0.5
    }

    /// Real time of a set-based workout: ~2 min per set (work + rest) plus 5 min warm-up.
    func estimateMinutes(_ exercises: [ExerciseEntry]) -> Double {
        let sets = exercises.reduce(0) { $0 + $1.sets.count }
        guard sets > 0 else { return 0 }
        return Double(sets) * 2 + 5
    }

    /// Looks like the old default (60 min regardless of sets) — worth recalculating.
    func looksOverestimated(_ w: Workout) -> Bool {
        if w.timed == true || w.manual == true { return false }
        let est = estimateMinutes(w.exercises)
        return est > 0 && w.durationMin >= est * 1.8 && abs(w.calories - estimateCalories(type: w.type, minutes: w.durationMin)) < 2
    }

    var weekWorkouts: [Workout] {
        let from = Date().adding(days: -6).startOfDay
        return db.workouts.filter { $0.date >= from }
    }

    /// Training streak: workouts in an unbroken chain. Rest days don't break it —
    /// days off by the training plan, or (without a plan) up to 2 free days in a row.
    var workoutStreakDays: Int {
        let plan = Set(db.profile.trainingDays ?? [])
        var count = 0
        var gap = 0
        var day = Date().startOfDay
        if workouts(on: day).isEmpty { day = day.adding(days: -1) }   // today isn't over yet
        for _ in 0..<730 {
            if !workouts(on: day).isEmpty {
                count += 1; gap = 0
            } else {
                let weekday = (Calendar.current.component(.weekday, from: day) + 5) % 7   // 0 = Mon
                if !plan.isEmpty {
                    if plan.contains(weekday) { break }    // a planned training day was missed
                } else {
                    gap += 1
                    if gap > 2 { break }
                }
            }
            day = day.adding(days: -1)
        }
        return count
    }

    // MARK: - Weight

    func addWeight(_ kg: Double, date: Date) {
        if let i = db.weights.firstIndex(where: { $0.date.isSameDay(date) }) {
            db.weights[i].kg = kg
            db.weights[i].date = date
        } else {
            db.weights.append(WeightEntry(date: date, kg: kg))
        }
    }

    func deleteWeight(_ id: UUID) { db.weights.removeAll { $0.id == id } }

    // MARK: - Water

    func water(on day: Date) -> Double {
        db.water.filter { $0.date.isSameDay(day) }.reduce(0) { $0 + $1.ml }
    }

    var glassMl: Double { db.profile.glassMl ?? 250 }

    /// Replace the day's total with an exact amount.
    func setWater(_ ml: Double, day: Date) {
        db.water.removeAll { $0.date.isSameDay(day) }
        if ml > 0 { db.water.append(WaterEntry(date: combine(day: day), ml: ml)) }
    }

    func addWater(_ ml: Double, day: Date) {
        if ml < 0 {
            let current = water(on: day)
            guard current > 0 else { return }
            if current + ml < 0 { setWater(0, day: day); return }
        }
        db.water.append(WaterEntry(date: combine(day: day), ml: ml))
    }

    // MARK: - Utils

    private func combine(day: Date) -> Date {
        if day.isSameDay(Date()) { return Date() }
        return Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
    }

    func resetAll() { db = DB() }
}
