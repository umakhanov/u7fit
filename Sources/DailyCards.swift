import SwiftUI

// MARK: - Season ("Зимняя дуга") with month calendar and weekly pledge

struct Season {
    let title: String
    let start: Date
    let end: Date

    static var current: Season {
        let cal = Calendar.current
        let now = Date()
        let y = cal.component(.year, from: now)
        let winterStart = cal.date(from: DateComponents(year: y, month: 11, day: 16)) ?? now
        let yearEnd = cal.date(from: DateComponents(year: y, month: 12, day: 31)) ?? now
        if now >= winterStart.startOfDay {
            return Season(title: "Зимняя дуга", start: winterStart, end: yearEnd)
        }
        // Otherwise: season = current month
        let ms = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
        let me = cal.date(byAdding: DateComponents(month: 1, day: -1), to: ms) ?? now
        return Season(title: "Сезон " + DF.string(now, "LLLL"), start: ms, end: me)
    }

    var totalDays: Int { (Calendar.current.dateComponents([.day], from: start.startOfDay, to: end.startOfDay).day ?? 0) + 1 }
    var dayIndex: Int { max(0, min(totalDays, (Calendar.current.dateComponents([.day], from: start.startOfDay, to: Date().startOfDay).day ?? 0))) }
}

struct SeasonCard: View {
    @EnvironmentObject var store: Store
    @State private var showCalendar = false

    var body: some View {
        let season = Season.current
        let trainedDays = store.workoutDays.filter { $0 >= season.start.startOfDay && $0 <= season.end }
        let planned = max(store.db.profile.trainingDays?.count ?? 3, 1)
        let weekDone = weekCount()
        return Card(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("СЕЗОН").font(.system(size: 11, weight: .bold)).kerning(2).foregroundStyle(Theme.text3)
                        Text(season.title).font(.title3.weight(.heavy)).foregroundStyle(Theme.text)
                    }
                    Spacer()
                    Text("День \(season.dayIndex) / \(season.totalDays)").font(.subheadline.weight(.heavy)).foregroundStyle(Theme.accent)
                }

                ClimbChart(season: season, trained: trainedDays)
                    .frame(height: 90)

                Text("Вершина: \(DF.string(season.end, "d MMMM")). Тренировок в сезоне: \(trainedDays.count). Возвращайся завтра — один день, один шаг.")
                    .font(.caption).foregroundStyle(Theme.text2)

                Button {
                    haptic(.medium)
                    store.pledge(!store.pledgedThisWeek)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6).stroke(store.pledgedThisWeek ? Color.clear : Theme.text3, lineWidth: 1.5)
                                .frame(width: 24, height: 24)
                            if store.pledgedThisWeek {
                                RoundedRectangle(cornerRadius: 6).fill(Theme.accent).frame(width: 24, height: 24)
                                Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Theme.onAccent)
                            }
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Я обязуюсь сделать \(planned) \(word(planned)) на этой неделе")
                                .font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
                                .multilineTextAlignment(.leading)
                            Text(store.pledgedThisWeek ? "Сделано \(weekDone) из \(planned). \(weekDone >= planned ? "Обещание выполнено" : "Держи слово!")"
                                                       : "Отметь, чтобы закрепить цель на неделю.")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card2.opacity(0.6)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(store.pledgedThisWeek ? Theme.accent.opacity(0.6) : Color.clear))
                }
                .buttonStyle(.plain)

                Button { withAnimation(.spring()) { showCalendar.toggle() } } label: {
                    HStack {
                        Image(systemName: "calendar")
                        Text(showCalendar ? "Скрыть календарь" : "Календарь месяца")
                        Spacer()
                        Image(systemName: showCalendar ? "chevron.up" : "chevron.down")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text2)
                }
                .buttonStyle(.plain)
                if showCalendar {
                    MonthCalendar(trained: store.workoutDays)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func weekCount() -> Int {
        let cal = Calendar.current
        let idx = (cal.component(.weekday, from: Date()) + 5) % 7
        let monday = Date().adding(days: -idx).startOfDay
        return (0..<7).filter { !store.workouts(on: monday.adding(days: $0)).isEmpty }.count
    }

    private func word(_ n: Int) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return "тренировку" }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return "тренировки" }
        return "тренировок"
    }
}

/// Rising "climb" line across the season; red dots on training days, a flag at the summit.
private struct ClimbChart: View {
    let season: Season
    let trained: Set<Date>

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let total = max(season.totalDays - 1, 1)
            let pos: (Int) -> CGPoint = { i in
                let x = w * CGFloat(i) / CGFloat(total)
                let wobble = sin(Double(i) * 0.9) * 4
                let y = h - 10 - (h - 24) * CGFloat(i) / CGFloat(total) + CGFloat(wobble)
                return CGPoint(x: x, y: y)
            }
            ZStack(alignment: .topLeading) {
                Path { p in
                    p.move(to: pos(0))
                    for i in 1...total { p.addLine(to: pos(i)) }
                }
                .stroke(Theme.text3.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [3, 4]))
                Path { p in
                    p.move(to: pos(0))
                    if season.dayIndex > 0 { for i in 1...min(season.dayIndex, total) { p.addLine(to: pos(i)) } }
                }
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                ForEach(0...total, id: \.self) { i in
                    let d = season.start.adding(days: i).startOfDay
                    if trained.contains(d) {
                        Circle().fill(Theme.accent).frame(width: 7, height: 7).position(pos(i))
                    }
                }
                Image(systemName: "figure.hiking")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .position(x: pos(min(season.dayIndex, total)).x, y: pos(min(season.dayIndex, total)).y - 14)
                Image(systemName: "flag.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.text)
                    .position(x: pos(total).x - 6, y: pos(total).y - 12)
            }
        }
    }
}

struct MonthCalendar: View {
    var trained: Set<Date>
    private let cal = Calendar.current

    var body: some View {
        let first = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let offset = (cal.component(.weekday, from: first) + 5) % 7
        return VStack(spacing: 8) {
            Text(DF.string(Date(), "LLLL yyyy").capitalized).font(.headline).foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(["П", "В", "С", "Ч", "П", "С", "В"].indices, id: \.self) { i in
                    Text(["П", "В", "С", "Ч", "П", "С", "В"][i]).font(.caption2.weight(.bold)).foregroundStyle(Theme.text3)
                }
                ForEach(0..<(offset + count), id: \.self) { i in
                    if i < offset {
                        Color.clear.frame(height: 34)
                    } else {
                        let d = cal.date(byAdding: .day, value: i - offset, to: first) ?? first
                        let isToday = cal.isDateInToday(d)
                        let done = trained.contains(d.startOfDay)
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(isToday ? Theme.accent : Theme.stroke, lineWidth: isToday ? 1.5 : 1)
                            Text("\(i - offset + 1)").font(.caption.weight(.semibold))
                                .foregroundStyle(d > Date() ? Theme.text3 : Theme.text)
                            if done {
                                Image(systemName: "xmark").font(.system(size: 22, weight: .light)).foregroundStyle(Theme.accent)
                            }
                        }
                        .frame(height: 34)
                    }
                }
            }
        }
    }
}

// MARK: - Guided tasks ("Задание 2 / 6")

struct TasksCard: View {
    @EnvironmentObject var store: Store
    @Binding var tab: Int
    var onWeight: () -> Void
    var onFood: () -> Void

    private struct Task: Identifiable {
        let id: String
        let title: String
        let hint: String
        let done: Bool
    }

    private var tasks: [Task] {
        [
            Task(id: "coach", title: "Создай тренировку с тренером", hint: "Напиши тренеру «составь тренировку на сегодня».", done: store.hasFlag("coach")),
            Task(id: "days", title: "Выбери свои дни", hint: "Дни тренировок — в настройках Атлета.", done: !(store.db.profile.trainingDays ?? []).isEmpty),
            Task(id: "food", title: "Запиши первую еду", hint: "Скан штрих-кода, фото или вручную.", done: !store.db.foods.isEmpty),
            Task(id: "weight", title: "Взвесься", hint: "Взвешивание утром натощак — самое точное.", done: store.db.weights.count >= 2 || store.db.weights.contains { Calendar.current.isDateInToday($0.date) }),
            Task(id: "workout", title: "Заверши тренировку", hint: "Начни тренировку и отмечай подходы.", done: !store.db.workouts.isEmpty),
            Task(id: "photo", title: "Добавь фото в журнал", hint: "Фото еды — в ленту Атлета.", done: !(store.db.posts ?? []).isEmpty)
        ].map { t in Task(id: t.id, title: t.title, hint: t.hint, done: t.done || store.hasFlag("skip_" + t.id)) }
    }

    var body: some View {
        let list = tasks
        let doneCount = list.filter(\.done).count
        if doneCount < list.count && !store.hasFlag("tasks_hidden"), let cur = list.first(where: { !$0.done }) {
            Card(padding: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "target").font(.title3).foregroundStyle(Theme.accent)
                            .frame(width: 40, height: 40)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.accent.opacity(0.14)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("ЗАДАНИЕ \(doneCount + 1) / \(list.count)").font(.system(size: 11, weight: .bold)).kerning(1.2).foregroundStyle(Theme.accent)
                            Text(cur.title).font(.headline).foregroundStyle(Theme.text)
                        }
                        Spacer()
                        Menu {
                            Button("Скрыть задания") { store.setFlag("tasks_hidden") }
                        } label: {
                            Image(systemName: "ellipsis").foregroundStyle(Theme.text3).frame(width: 30, height: 30)
                        }
                    }
                    Text(cur.hint).font(.caption).foregroundStyle(Theme.text2)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.card2)
                            Capsule().fill(Theme.accent).frame(width: geo.size.width * CGFloat(doneCount) / CGFloat(list.count))
                        }
                    }
                    .frame(height: 5)
                    HStack(spacing: 10) {
                        Button { go(cur.id) } label: {
                            Label("Показать", systemImage: "arrow.right")
                                .font(.subheadline.weight(.bold))
                                .padding(.horizontal, 18).frame(height: 40)
                                .background(Capsule().fill(Theme.accent))
                                .foregroundStyle(Theme.onAccent)
                        }
                        .buttonStyle(.plain)
                        Button("Пропустить") { withAnimation { store.setFlag("skip_" + cur.id) } }
                            .font(.subheadline).foregroundStyle(Theme.text2)
                        Spacer()
                    }
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
        }
    }

    private func go(_ id: String) {
        haptic(.medium)
        switch id {
        case "coach": AppNav.shared.showCoach = true
        case "days", "photo": tab = 3
        case "food": onFood()
        case "weight": onWeight()
        default: tab = 2
        }
    }
}

// MARK: - Next meal (Food tab)

struct NextMealCard: View {
    @EnvironmentObject var store: Store
    var date: Date
    var onScan: () -> Void
    var onAdd: () -> Void

    var body: some View {
        let t = store.totals(on: date)
        let left = max(0, store.calorieGoal + store.burned(on: date) - t.kcal)
        let proteinLeft = max(0, store.proteinGoal - t.protein)
        let pct = store.calorieGoal > 0 ? t.kcal / store.calorieGoal * 100 : 0
        return Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Circle().fill(Theme.accent).frame(width: 8, height: 8)
                    Text("Следующий приём пищи · \(MealType.byTime().title)").font(.subheadline.weight(.bold)).foregroundStyle(Theme.accent)
                    Spacer()
                    Text("\(Int(pct))% цели").font(.caption).foregroundStyle(Theme.text3)
                }
                (Text("Осталось ").foregroundColor(Theme.text)
                 + Text("\(fmt(left)) ккал").fontWeight(.heavy).foregroundColor(Theme.text)
                 + Text(" и ").foregroundColor(Theme.text)
                 + Text("\(fmt(proteinLeft)) г белка").fontWeight(.heavy).foregroundColor(Theme.accent)
                 + Text(" на сегодня.").foregroundColor(Theme.text))
                    .font(.body)
                HStack(spacing: 10) {
                    Button(action: onScan) {
                        Label("Скан", systemImage: "barcode.viewfinder")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().stroke(Theme.text3.opacity(0.5)))
                            .foregroundStyle(Theme.text)
                    }
                    .buttonStyle(.plain)
                    Button(action: onAdd) {
                        Label("Добавить", systemImage: "plus")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().fill(Theme.accent))
                            .foregroundStyle(Theme.onAccent)
                    }
                    .buttonStyle(.plain)
                }
                if store.db.profile.goal == .lose || proteinLeft > 0 {
                    Text(tip(proteinLeft: proteinLeft)).font(.caption).foregroundStyle(Theme.text2)
                }
            }
        }
    }

    private func tip(proteinLeft: Double) -> String {
        if proteinLeft > 60 { return "Белок — в приоритете: курица, творог, яйца или греческий йогурт закроют его быстрее всего." }
        if proteinLeft > 20 { return "Добери белок: стакан кефира или порция творога — и день закрыт." }
        return "Белок почти закрыт — отлично. Добавь овощей для клетчатки."
    }
}
