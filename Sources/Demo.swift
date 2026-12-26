import SwiftUI

// Screens with invented data for checking the design on a simulator. Not part of the released app.
#if DEBUG
enum Demo {
    static let screen: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-demo"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }()
    static var on: Bool { screen != nil }

    private static func rnd(_ s: inout UInt64) -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) }

    static func fill(_ store: Store) {
        var db = DB(), seed: UInt64 = 42
        db.onboarded = true
        db.profile.name = "Alex"; db.profile.birthYear = 1996; db.profile.heightCm = 178; db.profile.goalWeight = 74; db.profile.goal = .lose
        db.profile.devices = ["garmin", "whoop", "samsung"]
        db.weights = (0..<8).map { WeightEntry(date: Date().adding(days: -28 + $0 * 4), kg: 78 - Double($0) * 0.25) }
        db.steps = [:]
        let cal = Calendar.current
        for i in 0..<60 { db.steps![Store.hrDayKey(Date().adding(days: -i))] = 6000 + rnd(&seed) * 7000 }
        store.db = db
        guard screen != "empty" else { return }
        var hr: [String: HRDay] = [:]
        for i in (0..<60).reversed() {
            let key = Store.hrDayKey(Date().adding(days: -i))
            var d = HRDay()
            let rest = 54 + rnd(&seed) * 5
            if i < 8 {
                var m = Array(repeating: 0, count: 1440)
                for k in 0..<1440 {
                    let night = k < 430
                    var v = night ? rest + 3 + 4 * sin(Double(k) / 45) : 74 + 9 * sin(Double(k) / 60) + 6 * sin(Double(k) / 17)
                    if k > 1090 && k < 1140 { v = 128 + 26 * sin(Double(k - 1090) / 16) }
                    if k > 800 && k < 822 { v = 118 }
                    if k > 640 && k < 690 { continue }
                    m[k] = Int(v + rnd(&seed) * 5)
                }
                d.mins = m
            } else { d.n = 1300; d.rest = rest; d.trimp = 60 + rnd(&seed) * 160; d.peak = 160; d.kcal = 200 }
            d.nightRest = rest; d.hkRest = rest.rounded()
            d.sleepHK = true; d.sleepSrc = "Garmin Connect"
            let a = 130 + Int(rnd(&seed) * 60), len = 400 + Int(rnd(&seed) * 100)
            d.sleepStart = a; d.sleepEnd = a + len
            var segs: [[Int]] = [], t = a, c = 0
            let pat = [3, 4, 3, 5, 3, 4, 2, 3, 5]
            while t < a + len { let l = 14 + Int(rnd(&seed) * 34); let k = pat[c % pat.count], q = k == 2 ? 6 : l; segs.append([t, min(a + len, t + q), k]); t += q; c += 1 }
            d.segs = segs
            func sum(_ k: Int) -> Double { Double(segs.filter { $0[2] == k }.reduce(0) { $0 + $1[1] - $1[0] }) }
            d.core = sum(3); d.deep = sum(4); d.rem = sum(5); d.awake = sum(2); d.wakeUps = 3
            d.sleepMin = sum(3) + sum(4) + sum(5)
            d.sdnn = 58 + rnd(&seed) * 22; d.hrvSrc = "x"
            d.resp = 14.2 + rnd(&seed); d.spo2 = 96 + (rnd(&seed) * 2).rounded(); d.temp = 35.1 + rnd(&seed) * 0.5
            if i % 9 == 0 { d.vo2 = 46.5 }
            d.dist = 4.2 + rnd(&seed) * 4; d.floors = 6 + (rnd(&seed) * 8).rounded(); d.exMin = 34 + (rnd(&seed) * 30).rounded(); d.hrr = 31; d.walkHR = 96
            hr[key] = d
        }
        store.db.hr = hr
        store.upgradeHR()
        let start = cal.startOfDay(for: Date())
        let sets = [WorkoutSet(reps: 10, weight: 60), WorkoutSet(reps: 8, weight: 65), WorkoutSet(reps: 8, weight: 65)]
        store.db.workouts = [Workout(date: start.addingTimeInterval(1090 * 60), type: .strength, title: "", durationMin: 50, calories: 210, exercises: [ExerciseEntry(name: "Жим лёжа", sets: sets)], timed: true, netKcal: true)]
        if screen == "coach" || screen == "week" {
            func it(_ n: String, _ s: Int, _ r: String, _ w: Double?, _ rest: String?) -> CoachPlanItemDTO { CoachPlanItemDTO(name: n, sets: s, reps: r, rest: rest, detail: nil, weight: w) }
            let a = CoachPlanBlockDTO(title: "Понедельник — грудь и трицепс", items: [it("Жим лёжа", 4, "8–10", 62.5, "90 сек"), it("Жим гантелей на наклонной", 3, "10–12", 22.5, "90 сек"), it("Разгибания на блоке", 3, "12–15", nil, "60 сек")])
            let b = CoachPlanBlockDTO(title: "Среда — кардио и растяжка", items: [it("Бег", 1, "20 мин", nil, nil), it("Растяжка икр, ладони на стене", 2, "30 сек", nil, nil)])
            var m = CoachMessage(role: "assistant", text: "Грудь отдыхала три дня, поэтому сегодня жим. Вес чуть выше прошлого раза.")
            m.plan = CoachPlanDTO(title: screen == "week" ? "Неделя" : "День груди", intro: "Начни с жима, пока есть силы.", blocks: screen == "week" ? [a, b] : [a], tips: ["Оставляй 1–2 повтора в запасе."], week: screen == "week")
            m.next = ["Сделай короче", "Замени жим", "А что завтра?"]
            CoachChats.save(CoachChat(id: UUID(), updated: Date(), messages: [CoachMessage(role: "user", text: "Составь тренировку на сегодня"), m]), login: store.login)
        }
        // today must look like a finished day whatever the simulator clock says
    }
}

struct DemoRoot: View {
    @EnvironmentObject var store: Store
    private var day: Date { Date() }
    var body: some View {
        Group {
            switch Demo.screen {
            case "p1": page { PulseDayCard(day: day, d: d, mins: d.mins ?? []); ForEach(store.openBouts(day)) { BoutQuestion(day: day, bout: $0) } }
            case "p2": page { NightCard(day: day, d: d) {}; BurnCard(day: day) }
            case "p3": page { HealthGrid(day: day); TrendsCard(day: day) }
            case "p4": page { StressCard(day: day); if let w = store.db.workouts.first { WorkoutPulseCard(workout: w) } }
            case "devices": PulseSheet()
            case "garmin": DeviceSheet(device: Device.by("garmin")!)
            case "samsung": DeviceSheet(device: Device.by("samsung")!)
            case "picker": DevicePickerSheet()
            case "sleep": SleepDetailSheet(day: day)
            case "metric": MetricSheet(metric: .hrv, day: day)
            case "expick": ExerciseLibraryPicker { _ in }
            case "excardio": ExerciseLibraryPicker(place: .cardio) { _ in }
            case "exstretch": ExerciseLibraryPicker(place: .stretch) { _ in }
            case "exinfo": ExerciseInfoSheet(name: "Жим лёжа", group: nil, onReplace: { _ in })
            case "exinfo2": ExerciseInfoSheet(name: "Растяжка икр, ладони на стене", group: nil)
            case "coach": CoachView()
            case "week": CoachView()
            case "look": ScrollView { AppearancePicker().padding() }
            case "delete": DeleteAccountSheet()
            case "norm": NormSheet(date: day)
            case "settings": ProfileView()
            case "today": MainTabs().onAppear { ThemeSettings.shared.lastTab = 0 }
            default: BodyView()
            }
        }
    }
    private var d: HRDay { store.hrDay(day) ?? HRDay() }
    private func page<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        ScrollView { VStack(alignment: .leading, spacing: S.m) { c() }.padding(S.page) }.background(AppBackground())
    }
}
#endif
