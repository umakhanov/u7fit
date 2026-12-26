import Foundation

// Calorie target and macros. No UI: tested in Tests/main.swift with Tests/stubs.swift.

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
