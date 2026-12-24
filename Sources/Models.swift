import Foundation
import SwiftUI

enum Sex: String, Codable, CaseIterable, Identifiable {
    case male, female
    var id: String { rawValue }
    var title: String { self == .male ? L("Мужской") : L("Женский") }
}

enum Goal: String, Codable, CaseIterable, Identifiable {
    case lose, maintain, gain
    var id: String { rawValue }
    var title: String {
        switch self {
        case .lose: return L("Похудеть")
        case .maintain: return L("Держать вес")
        case .gain: return L("Набрать массу")
        }
    }
    var adjust: Double { 0 }
}

/// Everyday activity WITHOUT workouts (workouts are added separately, like MyFitnessPal / FatSecret).
enum Activity: String, Codable, CaseIterable, Identifiable {
    case minimal, light, moderate, high, extreme
    var id: String { rawValue }
    var title: String {
        switch self {
        case .minimal: return L("Сидячий (офис, учёба)")
        case .light: return L("Немного хожу")
        case .moderate: return L("На ногах полдня")
        case .high: return L("Весь день на ногах")
        case .extreme: return L("Физическая работа")
        }
    }
    var factor: Double {
        switch self {
        case .minimal: return 1.2
        case .light: return 1.3
        case .moderate: return 1.4
        case .high: return 1.55
        case .extreme: return 1.7
        }
    }
    /// Steps already included in this lifestyle factor — only steps above it are extra burn.
    var baseSteps: Double {
        switch self {
        case .minimal: return 3000
        case .light: return 5000
        case .moderate: return 7000
        case .high: return 10000
        case .extreme: return 12000
        }
    }
}

enum Nutrition {
    /// Daily calorie target.
    /// Adults (18+): Mifflin–St Jeor × everyday activity (best-validated for adults).
    /// Under 18: Dietary Reference Intakes for Energy (NASEM, 2023) — built from doubly-labelled-water
    /// data on real kids and teens and includes the energy for growth; adult formulas underestimate teens.
    /// Activity here is everyday life WITHOUT workouts (those are added on top), so it maps to the lower
    /// NASEM activity categories.
    /// Goal: adults lose −20% (300–600 kcal), gain +10% (max +300). Teens: gentle −10% (max −300), gain +10%.
    static func calories(weight: Double, height: Double, age: Int, sex: Sex, activity: Activity, goal: Goal) -> Double {
        let teen = age < 18
        let tdee = teen ? teenEER(weight: weight, height: height, age: age, sex: sex, activity: activity)
                        : bmr(weight: weight, height: height, age: age, sex: sex) * activity.factor
        var target = tdee
        switch goal {
        case .lose: target = tdee - (teen ? min(tdee * 0.10, 300) : min(max(tdee * 0.20, 300), 600))
        case .gain: target = tdee + min(tdee * 0.10, 300)
        case .maintain: break
        }
        let floor: Double = teen ? (sex == .male ? 1900 : 1700) : (sex == .male ? 1500 : 1200)
        return (max(floor, target) / 10).rounded() * 10
    }

    static func bmr(weight: Double, height: Double, age: Int, sex: Sex) -> Double {
        let base = 10 * weight + 6.25 * height - 5 * Double(age)
        return sex == .male ? base + 5 : base - 161
    }

    /// NASEM 2023 EER, ages 3–18. Categories: 0 inactive, 1 low active, 2 active, 3 very active.
    static func teenEER(weight: Double, height: Double, age: Int, sex: Sex, activity: Activity) -> Double {
        let a = Double(age)
        func eer(_ cat: Int) -> Double {
            if sex == .male {
                let growth: Double = age < 9 ? 15 : age < 14 ? 25 : 20
                switch cat {
                case 0: return -447.51 + 3.68 * a + 13.01 * height + 13.15 * weight + growth
                case 1: return 19.12 + 3.68 * a + 8.62 * height + 20.28 * weight + growth
                case 2: return -388.19 + 3.68 * a + 12.66 * height + 20.46 * weight + growth
                default: return -671.75 + 3.68 * a + 15.38 * height + 23.25 * weight + growth
                }
            } else {
                let growth: Double = age < 9 ? 15 : age < 14 ? 30 : 20
                switch cat {
                case 0: return 55.59 - 22.25 * a + 8.43 * height + 17.07 * weight + growth
                case 1: return -297.54 - 22.25 * a + 12.77 * height + 14.73 * weight + growth
                case 2: return -189.55 - 22.25 * a + 11.74 * height + 18.34 * weight + growth
                default: return -709.59 - 22.25 * a + 18.22 * height + 14.25 * weight + growth
                }
            }
        }
        switch activity {
        case .minimal: return eer(0) * 0.95          // sitting most of the day, no sport
        case .light: return eer(0)
        case .moderate: return (eer(0) + eer(1)) / 2
        case .high: return eer(1)
        case .extreme: return eer(2)
        }
    }

    /// Protein, fat, carbs in grams for a calorie target.
    /// Protein per kg of a healthy reference weight (BMI 25 cap for people with extra weight):
    ///  adults who train — lose 2.0, gain 1.8, maintain 1.6; adults who don't — 1.6 / 1.4 / 1.2; 65+ at least 1.2;
    ///  teens (growing, studies show ~1.4–1.5 g/kg already covers growth + sport) — train: lose 1.8, gain 1.6, maintain 1.5;
    ///  don't train: 1.2.
    /// Fat: teens 30% (norm 25–35%), adults 30% when losing, 25% when gaining, 28% otherwise; never below 0.8 g/kg
    ///  (0.7 if carbs would drop under 100 g). Carbs: the rest.
    static func macros(kcal: Double, weight: Double, height: Double, age: Int, goal: Goal, trains: Bool) -> (protein: Double, fat: Double, carbs: Double) {
        let h = height / 100
        let ref = h > 1 ? min(weight, 25 * h * h) : weight
        let teen = age < 18
        var perKg: Double
        if teen {
            perKg = trains ? (goal == .lose ? 1.8 : goal == .gain ? 1.6 : 1.5) : 1.2
        } else {
            perKg = trains ? (goal == .lose ? 2.0 : goal == .gain ? 1.8 : 1.6) : (goal == .lose ? 1.6 : goal == .gain ? 1.4 : 1.2)
            if age >= 65 { perKg = max(perKg, 1.2) }
        }
        let protein = (ref * perKg).rounded()
        let share: Double = teen ? 0.30 : goal == .lose ? 0.30 : goal == .gain ? 0.25 : 0.28
        var fat = max((ref * 0.8).rounded(), (kcal * share / 9).rounded())
        var carbs = (kcal - protein * 4 - fat * 9) / 4
        if carbs < 100 {
            fat = max((ref * 0.7).rounded(), ((kcal - protein * 4 - 100 * 4) / 9).rounded())
            carbs = (kcal - protein * 4 - fat * 9) / 4
        }
        return (protein, fat, max(0, carbs.rounded()))
    }
}

struct Profile: Codable, Equatable {
    var name: String = ""
    var sex: Sex = .male
    var birthYear: Int = 2000
    var heightCm: Double = 175
    var goalWeight: Double = 70
    var activity: Activity = .moderate
    var goal: Goal = .maintain
    var waterGoalMl: Double = 2500
    var glassMl: Double? = nil
    var customKcal: Double = 0
    var customProtein: Double? = nil   // own daily targets, grams; nil or 0 = calculated
    var customFat: Double? = nil
    var customCarbs: Double? = nil
    var stepsGoal: Double? = nil
    var countSteps: Bool? = nil
    var avatarURL: String? = nil
    var level: String? = nil          // beginner / middle / expert
    var trainingDays: [Int]? = nil    // 0 = Mon ... 6 = Sun
    var reason: String? = nil
    var place: String? = nil          // gym / street / home
    var trainingHour: Int? = nil      // reminder time, phone's local time zone (22:00 if nil)
    var trainingMinute: Int? = nil
    var remindersOff: Bool? = nil
}

enum TrainingLevel: String, CaseIterable, Identifiable {
    case beginner, middle, expert
    var id: String { rawValue }
    var title: String {
        switch self {
        case .beginner: return L("Новичок")
        case .middle: return L("Средний")
        case .expert: return L("Эксперт")
        }
    }
    var subtitle: String {
        switch self {
        case .beginner: return L("Только начинаешь или возвращаешься. Закрепим основы.")
        case .middle: return L("Техника неплохая, хочешь прогрессировать быстрее.")
        case .expert: return L("Работаешь с большими весами и хочешь выжать максимум.")
        }
    }
    var icon: String {
        switch self {
        case .beginner: return "leaf.fill"
        case .middle: return "flame.fill"
        case .expert: return "trophy.fill"
        }
    }
}

/// A journal post (FatSecret-style feed): meal photo, note, weight etc.
struct JournalPost: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var photoURL: String? = nil
    var text: String = ""
    var kcal: Double? = nil
    var meal: MealType? = nil
}

enum MealType: String, Codable, CaseIterable, Identifiable {
    case breakfast, lunch, dinner, snack
    var id: String { rawValue }
    var title: String {
        switch self {
        case .breakfast: return L("Завтрак")
        case .lunch: return L("Обед")
        case .dinner: return L("Ужин")
        case .snack: return L("Перекус")
        }
    }
    var icon: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "carrot.fill"
        }
    }
    var color: Color {
        switch self {
        case .breakfast: return Color(hex: 0xF0B33A)
        case .lunch: return Color(hex: 0xFF8A3D)
        case .dinner: return Color(hex: 0x8F7CFF)
        case .snack: return Color(hex: 0x3FC48C)
        }
    }
    static func byTime(_ d: Date = Date()) -> MealType {
        let h = Calendar.current.component(.hour, from: d)
        switch h {
        case 5..<11: return .breakfast
        case 11..<16: return .lunch
        case 16..<22: return .dinner
        default: return .snack
        }
    }
}

struct FoodItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var kcal: Double
    var protein: Double
    var fat: Double
    var carbs: Double
    var defaultGrams: Double = 100
    var sugar: Double? = nil
    var fiber: Double? = nil
    var salt: Double? = nil
    var satFat: Double? = nil
    var brand: String? = nil
    var barcode: String? = nil
}

struct Macros {
    var kcal: Double = 0
    var protein: Double = 0
    var fat: Double = 0
    var carbs: Double = 0
    var sugar: Double = 0
    var fiber: Double = 0
    var salt: Double = 0
}

/// Product returned by the barcode lookup (per 100 g).
struct ScannedProduct: Codable, Hashable, Identifiable {
    var id: String { code }
    var code: String
    var name: String? = nil
    var brand: String? = nil
    var image: String? = nil
    var kcal: Double? = nil
    var protein: Double? = nil
    var fat: Double? = nil
    var carbs: Double? = nil
    var sugar: Double? = nil
    var fiber: Double? = nil
    var salt: Double? = nil
    var satFat: Double? = nil
    var nutriscore: String? = nil
    var nova: Int? = nil
    var serving: Double? = nil
    var quantity: String? = nil
    var source: String? = nil
    var complete: Bool? = nil

    var displayName: String {
        let n = (name ?? "").trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? LF("Товар {0}", "\(code)") : n
    }

    /// Weight of the whole pack parsed from "500 g", "0,5 кг", "330 ml", "1 l".
    var packGrams: Double? {
        guard let q = quantity?.lowercased().replacingOccurrences(of: ",", with: ".") else { return nil }
        guard let r = q.range(of: #"(\d+(\.\d+)?)\s*(kg|кг|g|г|гр|ml|мл|l|л|cl)\b"#, options: .regularExpression) else { return nil }
        let part = String(q[r])
        guard let numRange = part.range(of: #"\d+(\.\d+)?"#, options: .regularExpression),
              let value = Double(part[numRange]) else { return nil }
        let unit = part[numRange.upperBound...].trimmingCharacters(in: .whitespaces)
        switch unit {
        case "kg", L("кг"), "l", L("л"): return value * 1000
        case "cl": return value * 10
        default: return value
        }
    }

    var asFoodItem: FoodItem {
        FoodItem(name: displayName, kcal: kcal ?? 0, protein: protein ?? 0, fat: fat ?? 0, carbs: carbs ?? 0,
                 defaultGrams: (serving ?? 0) > 0 ? serving! : 100,
                 sugar: sugar, fiber: fiber, salt: salt, satFat: satFat, brand: brand, barcode: code)
    }
}

struct FoodEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var meal: MealType
    var name: String
    var grams: Double
    var kcal100: Double
    var p100: Double
    var f100: Double
    var c100: Double
    var sugar100: Double? = nil
    var fiber100: Double? = nil
    var salt100: Double? = nil
    var satFat100: Double? = nil
    var brand: String? = nil
    var barcode: String? = nil

    var kcal: Double { kcal100 * grams / 100 }
    var protein: Double { p100 * grams / 100 }
    var fat: Double { f100 * grams / 100 }
    var carbs: Double { c100 * grams / 100 }
    var sugar: Double { (sugar100 ?? 0) * grams / 100 }
    var fiber: Double { (fiber100 ?? 0) * grams / 100 }
    var salt: Double { (salt100 ?? 0) * grams / 100 }
}

enum WorkoutType: String, Codable, CaseIterable, Identifiable {
    case strength, cardio, run, walk, cycling, swim, martial, yoga, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .strength: return L("Силовая")
        case .cardio: return L("Кардио")
        case .run: return L("Бег")
        case .walk: return L("Ходьба")
        case .cycling: return L("Велосипед")
        case .swim: return L("Плавание")
        case .martial: return L("Единоборства")
        case .yoga: return L("Растяжка")
        case .other: return L("Другое")
        }
    }
    var icon: String {
        switch self {
        case .strength: return "dumbbell.fill"
        case .cardio: return "heart.fill"
        case .run: return "figure.run"
        case .walk: return "figure.walk"
        case .cycling: return "bicycle"
        case .swim: return "figure.pool.swim"
        case .martial: return "figure.boxing"
        case .yoga: return "figure.mind.and.body"
        case .other: return "bolt.fill"
        }
    }
    var color: Color {
        switch self {
        case .strength: return Color(hex: 0xE5333A)
        case .cardio: return Color(hex: 0xFF4D8D)
        case .run: return Color(hex: 0xFF7A45)
        case .walk: return Color(hex: 0x3DDC97)
        case .cycling: return Color(hex: 0xFFC83D)
        case .swim: return Color(hex: 0x3DC8FF)
        case .martial: return Color(hex: 0xFF5A6E)
        case .yoga: return Color(hex: 0xC9A6FF)
        case .other: return Color(hex: 0x4D9BFF)
        }
    }
    var met: Double {
        switch self {
        case .strength: return 3.5
        case .cardio: return 7.0
        case .run: return 9.8
        case .walk: return 3.8
        case .cycling: return 7.5
        case .swim: return 7.0
        case .martial: return 9.0
        case .yoga: return 2.8
        case .other: return 4.0
        }
    }
}

/// A saved list of exercises to start from.
struct WorkoutTemplate: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var type: WorkoutType = .strength
    var exercises: [ExerciseEntry]
}

struct WorkoutSet: Codable, Identifiable, Hashable {
    var id = UUID()
    var reps: Double = 10
    var weight: Double = 0
    /// nil — working set; "warm", "fail", "drop" (same words on the website)
    var kind: String? = nil
    var isWarm: Bool { kind == SetKind.warm.rawValue }
}

extension Array where Element == WorkoutSet {
    /// Sets that count for records and tonnage: everything but warm-ups.
    var working: [WorkoutSet] { filter { !$0.isWarm } }
    /// Same numbers, new identity.
    var copied: [WorkoutSet] { map { WorkoutSet(reps: $0.reps, weight: $0.weight, kind: $0.kind) } }
}

struct ExerciseEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var sets: [WorkoutSet] = [WorkoutSet()]
    /// own rest between sets, seconds (nil — the common setting)
    var rest: Double? = nil
    /// superset number: neighbours with the same number are done back to back
    var ss: Int? = nil
    /// Tonnage of barbell/dumbbell/machine work. Pull-ups, push-ups and holds don't count here:
    /// their weight field is only the extra weight on a belt.
    /// Dumbbells in both hands: the field is one dumbbell, tonnage counts both.
    var volume: Double { SetMode.of(name) == .weighted ? sets.working.reduce(0) { $0 + $1.reps * $1.weight } * (SetMode.dumbbellPair(name) ? 2 : 1) : 0 }
}

struct Workout: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var type: WorkoutType
    var title: String
    var durationMin: Double
    var calories: Double
    var exercises: [ExerciseEntry]
    var note: String = ""
    /// true = duration was measured by the in-app timer (real time, not an estimate)
    var timed: Bool? = nil
    /// true = user typed time/kcal by hand — don't recalculate
    var manual: Bool? = nil
    /// true = calories already counted without resting burn (3.8+)
    var netKcal: Bool? = nil

    /// Own title if the user gave one; otherwise named by what was done:
    /// one exercise → its name («Молотки»), several → the muscles («Спина и бицепс»).
    var displayTitle: String {
        if !title.isEmpty { return title }
        guard type == .strength || type == .other, !exercises.isEmpty else { return type.title }
        let named = exercises.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        if named.count == 1 { return named[0].name.loc }
        var order: [MuscleGroup] = []
        var count: [MuscleGroup: Int] = [:]
        for e in named {
            guard let g = ExerciseLibrary.group(for: e.name, custom: []) else { continue }
            if count[g] == nil { order.append(g) }
            count[g, default: 0] += e.sets.count
        }
        let top = order.sorted { (count[$0] ?? 0) > (count[$1] ?? 0) }.prefix(3).map { $0.shortTitle }
        guard let first = top.first else { return type.title }
        let rest = top.dropFirst().map { $0.lowercased() }
        switch rest.count {
        case 0: return first
        case 1: return LF("{0} и {1}", "\(first)", "\(rest[0])")
        default: return LF("{0}, {1} и {2}", "\(first)", "\(rest[0])", "\(rest[1])")
        }
    }
    var isSetBased: Bool { setsCount > 0 }
    /// Short summary for lists: sets & volume for strength, minutes for cardio.
    var summary: String {
        var parts: [String] = []
        if isSetBased {
            let named = exercises.filter { !$0.sets.isEmpty }
            if named.count == 1, title.isEmpty {
                // the title already says which exercise — show how it went: «5×15 · 12,5 кг»
                parts.append(SetFormat.summary(named[0].sets, SetMode.of(named[0].name)))
            } else {
                parts.append("\(named.count) \(Workout.word(named.count, L("упражнение"), L("упражнения"), L("упражнений")))")
                parts.append("\(setsCount) \(Workout.word(setsCount, L("подход"), L("подхода"), L("подходов")))")
            }
            if timed == true { parts.append(LF("{0} мин", "\(fmt(durationMin))")) }
        } else {
            parts.append(LF("{0} мин", "\(fmt(durationMin))"))
        }
        parts.append(LF("{0} ккал", "\(fmt(calories))"))
        return parts.joined(separator: " · ")
    }
    static func word(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        if !Lang.isRu { return n == 1 ? one : many }
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return one }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return few }
        return many
    }
    var volume: Double { exercises.reduce(0) { $0 + $1.volume } }
    var setsCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }
}

struct WeightEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var kg: Double
}

struct WaterEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var ml: Double
}

enum Presets {
    static let foods: [FoodItem] = [
        FoodItem(name: L("Говядина варёная"), kcal: 254, protein: 25.8, fat: 16.8, carbs: 0, defaultGrams: 150),
        FoodItem(name: L("Куриная грудка варёная"), kcal: 137, protein: 29.8, fat: 1.8, carbs: 0.5, defaultGrams: 150),
        FoodItem(name: L("Свинина нежирная"), kcal: 142, protein: 19.4, fat: 7.1, carbs: 0, defaultGrams: 150),
        FoodItem(name: L("Филе индейки"), kcal: 112, protein: 24, fat: 1.5, carbs: 0, defaultGrams: 150),
        FoodItem(name: L("Лосось"), kcal: 208, protein: 20, fat: 13, carbs: 0, defaultGrams: 150),
        FoodItem(name: L("Треска"), kcal: 82, protein: 17.7, fat: 0.7, carbs: 0, defaultGrams: 150),
        FoodItem(name: L("Тунец консервированный"), kcal: 96, protein: 21, fat: 1, carbs: 0, defaultGrams: 100),
        FoodItem(name: L("Яйцо куриное"), kcal: 157, protein: 12.7, fat: 11.5, carbs: 0.7, defaultGrams: 55),
        FoodItem(name: L("Творог 5%"), kcal: 121, protein: 17.2, fat: 5, carbs: 1.8, defaultGrams: 200),
        FoodItem(name: L("Греческий йогурт 2%"), kcal: 73, protein: 10, fat: 2, carbs: 3.6, defaultGrams: 150),
        FoodItem(name: L("Молоко 2,5%"), kcal: 52, protein: 2.8, fat: 2.5, carbs: 4.7, defaultGrams: 250),
        FoodItem(name: L("Кефир 1%"), kcal: 40, protein: 3, fat: 1, carbs: 4, defaultGrams: 250),
        FoodItem(name: L("Сыр твёрдый"), kcal: 356, protein: 25, fat: 28, carbs: 0, defaultGrams: 30),
        FoodItem(name: L("Гречка варёная"), kcal: 110, protein: 4.2, fat: 1.1, carbs: 21.3, defaultGrams: 200),
        FoodItem(name: L("Рис варёный"), kcal: 116, protein: 2.2, fat: 0.5, carbs: 24.9, defaultGrams: 200),
        FoodItem(name: L("Овсянка на воде"), kcal: 88, protein: 3, fat: 1.7, carbs: 15, defaultGrams: 250),
        FoodItem(name: L("Макароны варёные"), kcal: 158, protein: 5.8, fat: 0.9, carbs: 30.9, defaultGrams: 200),
        FoodItem(name: L("Картофель варёный"), kcal: 82, protein: 2, fat: 0.4, carbs: 16.7, defaultGrams: 200),
        FoodItem(name: L("Хлеб белый"), kcal: 265, protein: 8.1, fat: 3.2, carbs: 49, defaultGrams: 30),
        FoodItem(name: L("Хлеб ржаной"), kcal: 200, protein: 6.6, fat: 1.2, carbs: 40, defaultGrams: 30),
        FoodItem(name: L("Банан"), kcal: 96, protein: 1.5, fat: 0.2, carbs: 21.8, defaultGrams: 120),
        FoodItem(name: L("Яблоко"), kcal: 47, protein: 0.4, fat: 0.4, carbs: 9.8, defaultGrams: 180),
        FoodItem(name: L("Огурец"), kcal: 15, protein: 0.8, fat: 0.1, carbs: 2.8, defaultGrams: 100),
        FoodItem(name: L("Помидор"), kcal: 20, protein: 1.1, fat: 0.2, carbs: 3.7, defaultGrams: 100),
        FoodItem(name: L("Авокадо"), kcal: 160, protein: 2, fat: 14.7, carbs: 8.5, defaultGrams: 100),
        FoodItem(name: L("Грецкие орехи"), kcal: 654, protein: 15.2, fat: 65.2, carbs: 7, defaultGrams: 30),
        FoodItem(name: L("Арахисовая паста"), kcal: 588, protein: 25, fat: 50, carbs: 20, defaultGrams: 20),
        FoodItem(name: L("Оливковое масло"), kcal: 898, protein: 0, fat: 99.8, carbs: 0, defaultGrams: 10),
        FoodItem(name: L("Протеин сывороточный"), kcal: 380, protein: 75, fat: 5, carbs: 8, defaultGrams: 30),
        FoodItem(name: L("Сахар"), kcal: 399, protein: 0, fat: 0, carbs: 99.8, defaultGrams: 10),
        FoodItem(name: L("Кола"), kcal: 42, protein: 0, fat: 0, carbs: 10.6, defaultGrams: 330),
        FoodItem(name: L("Пицца"), kcal: 266, protein: 11, fat: 10, carbs: 33, defaultGrams: 250),
        FoodItem(name: L("Шаурма"), kcal: 215, protein: 10, fat: 11, carbs: 19, defaultGrams: 350),
        FoodItem(name: L("Борщ"), kcal: 49, protein: 1.1, fat: 2.2, carbs: 6.7, defaultGrams: 300),
        FoodItem(name: L("Наси горенг"), kcal: 168, protein: 6, fat: 6.5, carbs: 22, defaultGrams: 300),
    ]

    static let exercises: [String] = [
        L("Жим лёжа"), L("Жим гантелей на наклонной"), L("Разведения гантелей"), L("Отжимания на брусьях"), L("Отжимания"),
        L("Подтягивания"), L("Тяга штанги в наклоне"), L("Тяга верхнего блока"), L("Тяга гантели одной рукой"), L("Становая тяга"),
        L("Приседания со штангой"), L("Жим ногами"), L("Выпады"), L("Разгибания ног"), L("Сгибания ног"), L("Подъёмы на носки"),
        L("Жим стоя"), L("Махи гантелями в стороны"), L("Подъём на бицепс"), L("Молотки"), L("Французский жим"), L("Разгибания на блоке"),
        L("Планка"), L("Скручивания"), L("Подъём ног в висе"), L("Берпи"), L("Скакалка"), L("Бег"), L("Велотренажёр"), L("Гребной тренажёр")
    ]
}

// MARK: - AI recognition

struct AIItemDTO: Codable {
    var name: String
    var portion: String?
    var count: Int?
    var grams: Double?
    var kcal: Double?
    var protein: Double?
    var fat: Double?
    var carbs: Double?
    var sugar: Double?
    var fiber: Double?
    var salt: Double?
    var isWater: Bool?
    var confidence: String?
}

struct AIResultDTO: Codable {
    var items: [AIItemDTO]
    var note: String?
}

/// One recognized food. Base values are for the whole portion as the AI estimated it; `factor` scales it.
struct AIItem: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var portion: String
    var grams: Double
    var kcal: Double
    var protein: Double
    var fat: Double
    var carbs: Double
    var sugar: Double
    var fiber: Double
    var salt: Double
    var isWater: Bool
    var confidence: String
    var factor: Double = 1
    var included = true

    init(dto: AIItemDTO) {
        name = dto.name
        portion = dto.portion ?? ""
        grams = dto.grams ?? 0
        kcal = dto.kcal ?? 0
        protein = dto.protein ?? 0
        fat = dto.fat ?? 0
        carbs = dto.carbs ?? 0
        sugar = dto.sugar ?? 0
        fiber = dto.fiber ?? 0
        salt = dto.salt ?? 0
        isWater = dto.isWater ?? false
        confidence = dto.confidence ?? "medium"
    }

    var totalGrams: Double { grams * factor }
    var totalKcal: Double { kcal * factor }

    /// Converts to a per-100 g FoodItem so it lands in the diary like any other product.
    var asFoodItem: FoodItem {
        let g = grams > 0 ? grams : 100
        let k = 100 / g
        return FoodItem(name: name, kcal: kcal * k, protein: protein * k, fat: fat * k, carbs: carbs * k,
                        defaultGrams: g, sugar: sugar * k, fiber: fiber * k, salt: salt * k)
    }
}

struct AIResult {
    var items: [AIItem]
    var note: String
}

// MARK: - AI coach

struct CoachMessage: Identifiable, Hashable, Codable {
    var id = UUID()
    var role: String          // "user" / "assistant"
    var text: String
    var workout: Workout? = nil
    var plan: CoachPlanDTO? = nil
    var offTopic = false
    var saved = false
    var removed = false
    var superseded = false
}

/// One saved conversation with the coach. Kept on the device, newest first.
struct CoachChat: Identifiable, Codable, Hashable {
    var id = UUID()
    var updated = Date()
    var messages: [CoachMessage] = []

    var title: String {
        if let w = messages.last(where: { $0.workout != nil && !$0.removed })?.workout { return w.displayTitle }
        if let p = messages.last(where: { $0.plan != nil })?.plan?.title, !p.isEmpty { return p }
        return messages.first(where: { $0.role == "user" })?.text ?? L("Новый чат")
    }
    var hasWorkout: Bool { messages.contains { $0.workout != nil && $0.saved && !$0.removed } }
    var hasPlan: Bool { messages.contains { $0.plan != nil } }
}

/// Coach chats on disk, one file per account. Keeps the 40 most recent.
enum CoachChats {
    private static func url(_ login: String) -> URL {
        let safe = login.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("coach-\(safe.isEmpty ? "me" : safe).json")
    }
    static func load(_ login: String) -> [CoachChat] {
        guard let d = try? Data(contentsOf: url(login)), let list = try? JSONDecoder().decode([CoachChat].self, from: d) else { return [] }
        return list.sorted { $0.updated > $1.updated }
    }
    static func save(_ chat: CoachChat, login: String) {
        var list = load(login).filter { $0.id != chat.id }
        if !chat.messages.isEmpty { list.insert(chat, at: 0) }
        write(Array(list.sorted { $0.updated > $1.updated }.prefix(40)), login)
    }
    static func delete(_ id: UUID, login: String) { write(load(login).filter { $0.id != id }, login) }
    private static func write(_ list: [CoachChat], _ login: String) {
        if let d = try? JSONEncoder().encode(list) { try? d.write(to: url(login), options: .atomic) }
    }
}

struct CoachPlanItemDTO: Codable, Hashable {
    var name: String
    var sets: Int?
    var reps: String?
    var rest: String?
    var detail: String?
}
struct CoachPlanBlockDTO: Codable, Hashable {
    var title: String?
    var items: [CoachPlanItemDTO]
}
struct CoachPlanDTO: Codable, Hashable {
    var title: String?
    var intro: String?
    var blocks: [CoachPlanBlockDTO]
    var tips: [String]?

    /// Turn the plan's strength items into a workout the session screen can run.
    func toWorkout() -> Workout {
        var ex: [ExerciseEntry] = []
        for b in blocks {
            for it in b.items where (it.sets ?? 0) > 0 {
                let digits = (it.reps ?? "").prefix { $0.isNumber }
                let reps = Double(String(digits)) ?? 10
                ex.append(ExerciseEntry(name: it.name, sets: (0..<(it.sets ?? 3)).map { _ in WorkoutSet(reps: reps, weight: 0) }))
            }
        }
        return Workout(date: Date(), type: .strength, title: title ?? "", durationMin: 0, calories: 0, exercises: ex, note: "")
    }

    /// Short text version sent back to the server as chat history.
    var asText: String {
        var lines: [String] = [title ?? L("План")]
        for b in blocks {
            lines.append((b.title ?? "") + ": " + b.items.map { i in
                i.name + ((i.sets ?? 0) > 0 ? " \(i.sets!)×\(i.reps ?? "")" : "")
            }.joined(separator: ", "))
        }
        return lines.joined(separator: "\n")
    }
}

struct CoachSetDTO: Codable { var reps: Double?; var weight: Double? }
struct CoachExerciseDTO: Codable { var name: String; var sets: [CoachSetDTO]? }
struct CoachWorkoutDTO: Codable {
    var type: String?
    var title: String?
    var durationMin: Double?
    var calories: Double?
    var exercises: [CoachExerciseDTO]?
    var note: String?

    func toWorkout(date: Date) -> Workout {
        let ex = (exercises ?? []).map { e in
            ExerciseEntry(name: e.name, sets: (e.sets ?? []).map { WorkoutSet(reps: $0.reps ?? 0, weight: $0.weight ?? 0) })
        }
        return Workout(date: date, type: WorkoutType(rawValue: type ?? "") ?? (ex.isEmpty ? .other : .strength),
                       title: title ?? "", durationMin: durationMin ?? 0, calories: calories ?? 0,
                       exercises: ex, note: note ?? "")
    }
}
struct CoachResponseDTO: Codable {
    var reply: String?
    var needInfo: Bool?
    var workout: CoachWorkoutDTO?
    var plan: CoachPlanDTO?
    var offTopic: Bool?
}
