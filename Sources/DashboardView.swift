import SwiftUI
import Charts

struct DashboardView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var steps: StepsManager
    @Binding var tab: Int
    @State private var showFood = false
    @State private var showWorkout = false
    @State private var showWeight = false
    @State private var showScanner = false
    @State private var showAI = false
    @State private var showAICamera = false
    @State private var drift = false
    @State private var showSteps = false
    @State private var appeared = false

    private var today: Date { Date() }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    header
                    todayCard
                    quickActions
                    TasksCard(tab: $tab, onWeight: { showWeight = true }, onFood: { showFood = true })
                    SectionLabel(title: "Неделя")
                    weekTraining
                    SeasonCard()
                    SectionLabel(title: "Тело")
                    HStack(spacing: 12) {
                        weightCard
                        waterCard
                    }
                    StepsCard { showSteps = true }
                    weekCard
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 20)
            }
            .tabBarRoom()
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                withAnimation(.easeOut(duration: 0.5)) { appeared = true }
                steps.refresh(store: store)
            }
            .sheet(isPresented: $showFood) { AddFoodSheet(date: Date(), meal: MealType.byTime()).environmentObject(store) }
            .sheet(isPresented: $showWorkout) { EditWorkoutSheet(workout: nil).environmentObject(store) }
            .sheet(isPresented: $showWeight) { AddWeightSheet().environmentObject(store) }
            .sheet(isPresented: $showSteps) { StepsView().environmentObject(store).environmentObject(steps) }
            .fullScreenCover(isPresented: $showAI) {
                AIFoodView(date: Date(), meal: MealType.byTime()) { showAI = false }
                    .environmentObject(store)
            }
            .fullScreenCover(isPresented: $showAICamera) {
                AIFoodView(date: Date(), meal: MealType.byTime(), startWithCamera: true) { showAICamera = false }
                    .environmentObject(store)
            }
            .fullScreenCover(isPresented: $showScanner) {
                ScanFlowView(date: Date(), meal: MealType.byTime()) { showScanner = false }
                    .environmentObject(store)
            }
        }
    }

    private var backgroundGlow: some View {
        ZStack(alignment: .top) {
            Theme.bg
            Theme.heroGradient
                .frame(height: 420)
                .opacity(drift ? 0.75 : 0.55)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 5).repeatForever(autoreverses: true)) { drift = true }
        }
    }

    /// Stance-like "this week" squares: filled = trained, outlined = planned day.
    private var weekTraining: some View {
        let cal = Calendar.current
        let weekdayIndex = (cal.component(.weekday, from: Date()) + 5) % 7
        let monday = Date().adding(days: -weekdayIndex).startOfDay
        let planned = Set(store.db.profile.trainingDays ?? [])
        let done = (0..<7).filter { !store.workouts(on: monday.adding(days: $0)).isEmpty }.count
        return Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Твои тренировки").font(.headline).foregroundStyle(Theme.text)
                        Text("Эта неделя").font(.caption).foregroundStyle(Theme.text3)
                    }
                    Spacer()
                    Text("\(done) / \(max(planned.count, done))")
                        .font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(Theme.accent)
                }
                HStack(spacing: 7) {
                    ForEach(0..<7, id: \.self) { i in
                        let d = monday.adding(days: i)
                        let trained = !store.workouts(on: d).isEmpty
                        let isPlanned = planned.contains(i)
                        let isToday = cal.isDateInToday(d)
                        VStack(spacing: 6) {
                            Text(["П", "В", "С", "Ч", "П", "С", "В"][i]).font(.caption.weight(.bold))
                                .foregroundStyle(isToday ? Theme.accent : Theme.text3)
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(trained ? Theme.accent : Theme.card2)
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(isPlanned && !trained ? Theme.accent.opacity(0.7) : Color.clear, lineWidth: 1.5)
                                if trained {
                                    Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(Theme.onAccent)
                                }
                            }
                            .frame(height: 40)
                        }
                    }
                }
            }
        }
        .onTapGesture { tab = 3 }
    }

    private var aiCard: some View {
        HStack(spacing: 14) {
                ZStack {
                    Circle().fill(.white.opacity(0.18)).frame(width: 54, height: 54)
                    Image(systemName: "sparkles").font(.system(size: 24, weight: .bold)).foregroundStyle(Theme.onAccent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Умный ввод").font(.headline).foregroundStyle(Theme.onAccent)
                    Text("Сфоткай тарелку или напиши «3 бургера и кола» — ИИ всё посчитает")
                        .font(.caption).foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Button {
                    haptic(.medium)
                    showAICamera = true
                } label: {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 17, weight: .bold))
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(.white))
                        .foregroundStyle(Theme.accent2)
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .background(
                ZStack {
                    LinearGradient(colors: [Theme.accent, Theme.accentDark],
                                   startPoint: drift ? .topLeading : .leading,
                                   endPoint: drift ? .bottomTrailing : .trailing)
                    Circle().fill(.white.opacity(0.1)).frame(width: 160).offset(x: 130, y: -50)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: Theme.accent2.opacity(0.35), radius: 16, y: 8)
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .onTapGesture {
                haptic(.medium)
                showAI = true
            }
    }

    // MARK: Header

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<12: return "Доброе утро"
        case 12..<17: return "Добрый день"
        case 17..<23: return "Добрый вечер"
        default: return "Доброй ночи"
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DF.string(Date(), "EEEE, d MMMM").capitalized)
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.text2)
                Text(store.db.profile.name.isEmpty ? greeting : "Привет, \(store.db.profile.name)")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer()
            if store.workoutStreakDays > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill").foregroundStyle(Theme.kcal)
                    Text("\(store.workoutStreakDays)").font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
                }
                .padding(.horizontal, 11).padding(.vertical, 7)
                .background(Capsule().fill(Theme.card))
            }
            Button { tab = 4 } label: {
                AvatarView(url: store.db.profile.avatarURL, name: store.db.profile.name.isEmpty ? store.login : store.db.profile.name, size: 46)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 10)
    }

    // MARK: Today

    private var todayCard: some View {
        let t = store.totals(on: today)
        let burned = store.burned(on: today)
        let goal = store.calorieGoal
        let left = goal - t.kcal + burned
        return Card(padding: 20) {
            VStack(spacing: 20) {
                HStack(spacing: 20) {
                    ZStack {
                        Circle().stroke(Theme.card2, lineWidth: 13)
                        Circle()
                            .trim(from: 0, to: CGFloat(min(max(t.kcal / max(goal + burned, 1), 0.001), 1)))
                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 13, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.spring(response: 0.8), value: t.kcal)
                        VStack(spacing: 0) {
                            Text(fmt(abs(left)))
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(left >= 0 ? Theme.text : Theme.bad)
                                .contentTransition(.numericText())
                            Text(left >= 0 ? "ккал осталось" : "ккал сверху")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                    }
                    .frame(width: 132, height: 132)
                    VStack(alignment: .leading, spacing: 14) {
                        todayLine("Съедено", t.kcal, Theme.accent)
                        todayLine("Сожжено", burned, Theme.kcal)
                        todayLine("Норма", goal, Theme.text3)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 14) {
                    MacroBar(title: "Белки", value: t.protein, goal: store.proteinGoal, color: Theme.protein)
                    MacroBar(title: "Жиры", value: t.fat, goal: store.fatGoal, color: Theme.fat)
                    MacroBar(title: "Углеводы", value: t.carbs, goal: store.carbsGoal, color: Theme.carbs)
                }
            }
        }
        .onTapGesture { tab = 1 }
    }

    private func todayLine(_ title: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 4, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption).foregroundStyle(Theme.text2)
                Text("\(fmt(v))").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(Theme.text)
            }
        }
    }

    // MARK: Calories

    private var calorieCard: some View {
        let t = store.totals(on: today)
        let burned = store.burned(on: today)
        let goal = store.calorieGoal
        let left = goal - t.kcal + burned
        return Card(padding: 20) {
            HStack(spacing: 18) {
                ZStack {
                    RingView(progress: t.kcal / max(goal + burned, 1),
                             colors: [Theme.kcal, Theme.accent2, Theme.accent], lineWidth: 16)
                    VStack(spacing: 2) {
                        Text(fmt(abs(left)))
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text(left >= 0 ? "осталось" : "перебор")
                            .font(.caption).foregroundStyle(left >= 0 ? Theme.text2 : Theme.bad)
                    }
                }
                .frame(width: 140, height: 140)

                VStack(alignment: .leading, spacing: 14) {
                    statLine(icon: "fork.knife", color: Theme.kcal, title: "Съедено", value: t.kcal)
                    statLine(icon: "flame.fill", color: Theme.accent2, title: "Сожжено", value: burned)
                    statLine(icon: "target", color: Theme.accent, title: "Цель", value: goal)
                }
            }
        }
        .onTapGesture { tab = 1 }
    }

    private func statLine(icon: String, color: Color, title: String, value: Double) -> some View {
        HStack(spacing: 10) {
            IconBadge(system: icon, color: color, size: 34)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption).foregroundStyle(Theme.text2)
                Text("\(fmt(value)) ккал").font(.subheadline.weight(.bold))
            }
        }
    }

    // MARK: Macros

    private var macrosCard: some View {
        let t = store.totals(on: today)
        return Card {
            HStack(spacing: 14) {
                MacroBar(title: "Белки", value: t.protein, goal: store.proteinGoal, color: Theme.protein)
                MacroBar(title: "Жиры", value: t.fat, goal: store.fatGoal, color: Theme.fat)
                MacroBar(title: "Углеводы", value: t.carbs, goal: store.carbsGoal, color: Theme.carbs)
            }
        }
    }

    // MARK: Weight

    private var weightCard: some View {
        let weights = Array(store.sortedWeights.suffix(14))
        let change = store.currentWeight - store.startWeight
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    IconBadge(system: "scalemass.fill", color: Theme.accent, size: 30)
                    Spacer()
                    if weights.count > 1 {
                        Text("\(change > 0 ? "+" : "")\(fmt(change, 1))")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(changeColor(change))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(changeColor(change).opacity(0.15)))
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(fmt(store.currentWeight, 1)).font(.system(size: 26, weight: .heavy, design: .rounded))
                    Text("кг").font(.caption).foregroundStyle(Theme.text2)
                }
                if weights.count > 1 {
                    let minY = (weights.map(\.kg).min() ?? 0) - 0.5
                    let maxY = (weights.map(\.kg).max() ?? 0) + 0.5
                    Chart(weights) { w in
                        LineMark(x: .value("d", w.date), y: .value("kg", w.kg))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(Theme.accentGradient)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                    .chartXAxis(.hidden).chartYAxis(.hidden)
                    .chartYScale(domain: minY...maxY)
                    .frame(height: 34)
                } else {
                    Text("Вес").font(.caption).foregroundStyle(Theme.text2).frame(height: 34, alignment: .bottomLeading)
                }
            }
        }
        .onTapGesture { tab = 4 }
    }

    private func changeColor(_ change: Double) -> Color {
        let goal = store.db.profile.goal
        if abs(change) < 0.05 { return Theme.text2 }
        switch goal {
        case .lose: return change < 0 ? Theme.good : Theme.bad
        case .gain: return change > 0 ? Theme.good : Theme.bad
        case .maintain: return abs(change) < 1 ? Theme.good : Theme.fat
        }
    }

    // MARK: Water

    private var waterCard: some View {
        let ml = store.water(on: today)
        let goal = store.db.profile.waterGoalMl
        let p = min(ml / max(goal, 1), 1)
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    IconBadge(system: "drop.fill", color: Theme.water, size: 30)
                    Spacer()
                    Text("\(Int(p * 100))%").font(.caption.weight(.bold)).foregroundStyle(Theme.water)
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(fmt(ml / 1000, 2)).font(.system(size: 26, weight: .heavy, design: .rounded))
                    Text("/ \(fmt(goal / 1000, 1)) л").font(.caption).foregroundStyle(Theme.text2)
                }
                HStack(spacing: 8) {
                    Button { haptic(); store.addWater(-250, day: today) } label: {
                        Image(systemName: "minus").frame(maxWidth: .infinity, minHeight: 34)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card2))
                    }
                    Button { haptic(); store.addWater(250, day: today) } label: {
                        Image(systemName: "plus").frame(maxWidth: .infinity, minHeight: 34)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.water.opacity(0.25)))
                    }
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.text)
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Quick actions

    private var quickActions: some View {
        HStack(spacing: 10) {
            quickButton("Еда", icon: "fork.knife") { showFood = true }
            quickButton("Скан", icon: "barcode.viewfinder") { showScanner = true }
            quickButton("Фото", icon: "camera.fill") { showAICamera = true }
            quickButton("Вес", icon: "scalemass.fill") { showWeight = true }
        }
    }

    private func quickButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic(.medium)
            action()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 46, height: 46)
                    .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.accent.opacity(Theme.isDark ? 0.14 : 0.10)))
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.text)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.ink.opacity(Theme.isDark ? 0.07 : 0.05)))
        }
        .buttonStyle(.plain)
    }

    // MARK: Week

    private struct DayKcal: Identifiable {
        let id = UUID()
        let date: Date
        let kcal: Double
        let label: String
    }

    private var weekCard: some View {
        let days: [DayKcal] = (0..<7).reversed().map { i in
            let d = Date().adding(days: -i)
            return DayKcal(date: d, kcal: store.totals(on: d).kcal, label: DF.string(d, "EE"))
        }
        let goal = store.calorieGoal
        let avg = days.filter { $0.kcal > 0 }.map(\.kcal)
        let avgValue = avg.isEmpty ? 0 : avg.reduce(0, +) / Double(avg.count)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Калории за неделю").font(.headline)
                    Spacer()
                    Text("в среднем \(fmt(avgValue))").font(.caption).foregroundStyle(Theme.text2)
                }
                Chart {
                    ForEach(days) { d in
                        BarMark(x: .value("День", d.label), y: .value("ккал", d.kcal), width: .ratio(0.55))
                            .foregroundStyle(
                                d.kcal > goal * 1.05
                                ? AnyShapeStyle(Theme.bad.gradient)
                                : AnyShapeStyle(LinearGradient(colors: [Theme.accent2, Theme.accent], startPoint: .top, endPoint: .bottom))
                            )
                            .cornerRadius(6)
                    }
                    RuleMark(y: .value("Цель", goal))
                        .foregroundStyle(Theme.ink.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine().foregroundStyle(Theme.ink.opacity(0.05))
                        AxisValueLabel().foregroundStyle(Theme.text3)
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.text2) }
                }
                .frame(height: 160)
            }
        }
    }

    // MARK: Workouts

    private var todayWorkouts: some View {
        let list = store.workouts(on: today)
        let week = store.weekWorkouts
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Тренировки").font(.headline)
                    Spacer()
                    Text("за 7 дней: \(week.count) · \(fmt(week.reduce(0) { $0 + $1.durationMin })) мин")
                        .font(.caption).foregroundStyle(Theme.text2)
                }
                if list.isEmpty {
                    HStack(spacing: 12) {
                        IconBadge(system: "figure.run", color: Theme.text2)
                        Text("Сегодня ещё не было тренировок").font(.subheadline).foregroundStyle(Theme.text2)
                    }
                } else {
                    ForEach(list) { w in WorkoutRow(workout: w) }
                }
            }
        }
        .onTapGesture { tab = 2 }
    }
}
