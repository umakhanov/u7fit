import SwiftUI
import Charts

/// «Сегодня» — the day at a glance.
struct DashboardView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var steps: StepsManager
    @Binding var tab: Int
    @State private var showFood = false
    @State private var showWeight = false
    @State private var showScanner = false
    @State private var showAICamera = false
    @State private var showSteps = false

    private var today: Date { Date() }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    header.appearIn(0)
                    hero.appearIn(1)
                    if store.hasPulseData { BodySummaryCard { tab = 4 }.appearIn(2) }
                    quickActions.appearIn(2)
                    coachEntry.appearIn(3)
                    TasksCard(tab: $tab, onWeight: { showWeight = true }, onFood: { showFood = true }).appearIn(4)

                    SectionLabel(title: L("Неделя")).appearIn(5)
                    weekTraining.appearIn(5)
                    SeasonCard().appearIn(6)

                    SectionLabel(title: L("Тело")).appearIn(7)
                    weightCard.appearIn(7)
                    WaterCard(date: today).appearIn(8)
                    StepsCard { showSteps = true }.appearIn(8)
                    weekCard.appearIn(8)
                }
                .padding(.horizontal, S.page)
                .padding(.bottom, S.l)
            }
            .tabBarRoom()
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { steps.refresh(store: store) }
            .sheet(isPresented: $showFood) { AddFoodSheet(date: Date(), meal: MealType.byTime()).environmentObject(store) }
            .sheet(isPresented: $showWeight) { AddWeightSheet().environmentObject(store) }
            .sheet(isPresented: $showSteps) { StepsView().environmentObject(store).environmentObject(steps) }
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

    // MARK: Header

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<12: return L("Доброе утро")
        case 12..<18: return L("Добрый день")
        case 18..<23: return L("Добрый вечер")
        default: return L("Доброй ночи")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(DF.string(Date(), "EEEE, d MMMM"), color: Theme.accent)
                Text((store.db.profile.name.isEmpty ? greeting : store.db.profile.name).uppercased())
                    .font(F.display).foregroundStyle(Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer()
            if store.workoutStreakDays > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.kcal)
                    Text("\(store.workoutStreakDays)").font(F.number(15)).foregroundStyle(Theme.text)
                }
                .padding(.horizontal, 12).frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
            }
            Button { tab = 3 } label: {
                AvatarView(url: store.db.profile.avatarURL, name: store.db.profile.name.isEmpty ? store.login : store.db.profile.name, size: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, S.s)
    }

    // MARK: Hero — the day in three rings and one big number

    private var hero: some View {
        let t = store.totals(on: today)
        let allow = store.allowance(on: today)
        let left = allow - t.kcal
        let st = store.steps(on: today)
        let foodColor = left >= 0 ? Theme.accent : Theme.bad
        return VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .center, spacing: 20) {
                TripleRings(values: [t.kcal / max(allow, 1), t.protein / max(store.proteinGoal, 1), st / max(store.stepsGoal, 1)],
                            colors: [foodColor, Theme.protein, Theme.kcal])
                    .frame(width: 128, height: 128)
                VStack(alignment: .leading, spacing: 14) {
                    legend(L("Еда"), "\(fmt(t.kcal))", LF("/ {0} ккал", "\(fmt(allow))"), foodColor)
                    legend(L("Белок"), "\(fmt(t.protein))", LF("/ {0} г", "\(fmt(store.proteinGoal))"), Theme.protein)
                    legend(L("Шаги"), fmt(st), "/ \(fmt(store.stepsGoal))", Theme.kcal)
                }
                Spacer(minLength: 0)
            }
            Rectangle().fill(Theme.stroke).frame(height: 1)
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(left >= 0 ? L("Осталось на сегодня") : L("Сверх нормы"), color: left >= 0 ? Theme.text2 : Theme.bad)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(fmt(abs(left)))
                            .font(F.number(60))
                            .foregroundStyle(left >= 0 ? Theme.text : Theme.bad)
                            .contentTransition(.numericText())
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(L("ККАЛ")).font(.system(size: 13, weight: .heavy)).tracking(1.2).foregroundStyle(Theme.text3)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 8) {
                    miniStat(L("Норма"), store.calorieGoal)
                    miniStat(L("Сожжено"), store.burned(on: today))
                }
            }
            HStack(spacing: S.m) {
                MacroBar(title: L("Белки"), value: t.protein, goal: store.proteinGoal, color: Theme.protein)
                MacroBar(title: L("Жиры"), value: t.fat, goal: store.fatGoal, color: Theme.fat)
                MacroBar(title: L("Углеводы"), value: t.carbs, goal: store.carbsGoal, color: Theme.carbs)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.cardFill))
        .overlay(alignment: .topTrailing) {
            // faint mountain watermark — the brand, not decoration for its own sake
            Image("Mark").resizable().scaledToFit().frame(width: 150)
                .opacity(Theme.isDark ? 0.05 : 0.07)
                .offset(x: 26, y: -6)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.cardEdge, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { tab = 1 }
    }

    private func legend(_ title: String, _ value: String, _ of: String, _ color: Color) -> some View {
        HStack(alignment: .center, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Eyebrow(title)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value).font(F.number(22)).foregroundStyle(Theme.text).contentTransition(.numericText())
                    Text(of).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text3).lineLimit(1)
                }
            }
        }
    }

    private func miniStat(_ title: String, _ v: Double) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Eyebrow(title, color: Theme.text3)
            Text(fmt(v)).font(F.number(20)).foregroundStyle(Theme.text)
        }
    }

    // MARK: Day card

    private var dayCard: some View {
        let t = store.totals(on: today)
        let burned = store.burned(on: today)
        let goal = store.calorieGoal
        let left = store.allowance(on: today) - t.kcal
        let progress = t.kcal / max(left + t.kcal, 1)
        return Card(padding: S.m + 4) {
            VStack(alignment: .leading, spacing: S.l) {
                HStack(alignment: .center, spacing: S.l) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(left >= 0 ? L("Осталось") : L("Сверх нормы")).font(F.sub).foregroundStyle(Theme.text2)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(fmt(abs(left)))
                                .font(F.number(44))
                                .foregroundStyle(left >= 0 ? Theme.text : Theme.bad)
                                .contentTransition(.numericText())
                            Text(L("ккал")).font(F.sub).foregroundStyle(Theme.text2)
                        }
                    }
                    Spacer(minLength: 0)
                    ZStack {
                        RingView(progress: progress, colors: [left >= 0 ? Theme.accent : Theme.bad], lineWidth: 10)
                        Text("\(Int(min(progress, 9.99) * 100))%").font(F.number(15)).foregroundStyle(Theme.text)
                    }
                    .frame(width: 76, height: 76)
                }
                HStack(spacing: 0) {
                    stat(L("Норма"), goal)
                    divider
                    stat(L("Съедено"), t.kcal)
                    divider
                    stat(L("Сожжено"), burned)
                }
                HStack(spacing: S.m) {
                    MacroBar(title: L("Белки"), value: t.protein, goal: store.proteinGoal, color: Theme.protein)
                    MacroBar(title: L("Жиры"), value: t.fat, goal: store.fatGoal, color: Theme.fat)
                    MacroBar(title: L("Углеводы"), value: t.carbs, goal: store.carbsGoal, color: Theme.carbs)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { tab = 1 }
    }

    private func stat(_ title: String, _ v: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(F.caption).foregroundStyle(Theme.text2)
            Text(fmt(v)).font(F.number(17)).foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var divider: some View {
        Rectangle().fill(Theme.stroke).frame(width: 1, height: 30).padding(.trailing, S.m)
    }

    // MARK: Quick actions

    private var quickActions: some View {
        HStack(spacing: 10) {
            quick(L("Еда"), "plus") { showFood = true }
            quick(L("Скан"), "barcode.viewfinder") { showScanner = true }
            quick(L("Фото"), "camera") { showAICamera = true }
            quick(L("Вес"), "scalemass") { showWeight = true }
        }
    }

    private func quick(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            action()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.text)
                    .frame(height: 24)
                Text(title).font(F.caption).foregroundStyle(Theme.text2)
            }
            .frame(maxWidth: .infinity, minHeight: 76)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke))
        }
        .buttonStyle(PressStyle())
    }

    // MARK: Coach entry

    private var coachEntry: some View {
        Button {
            haptic()
            AppNav.shared.showCoach = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "bubble.left.and.text.bubble.right.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.accent))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Тренер")).font(F.headline).foregroundStyle(Theme.text)
                    Text(L("План на день, техника, запись тренировки")).font(F.sub).foregroundStyle(Theme.text2).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text3)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
        }
        .buttonStyle(PressStyle())
    }

    // MARK: Week training

    private var weekTraining: some View {
        let cal = Calendar.current
        let weekdayIndex = (cal.component(.weekday, from: Date()) + 5) % 7
        let monday = Date().adding(days: -weekdayIndex).startOfDay
        let planned = Set(store.db.profile.trainingDays ?? [])
        let trained = (0..<7).map { !store.workouts(on: monday.adding(days: $0)).isEmpty }
        let done = trained.filter { $0 }.count
        return Card {
            VStack(alignment: .leading, spacing: S.m) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L("Тренировки")).font(F.headline)
                    Spacer()
                    Text(LF("{0} из {1}", "\(done)", "\(max(planned.count, done))")).font(F.number(15)).foregroundStyle(Theme.text2)
                }
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in
                        let d = monday.adding(days: i)
                        let isToday = cal.isDateInToday(d)
                        VStack(spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(trained[i] ? Theme.accent : Theme.card2)
                                if planned.contains(i) && !trained[i] {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Theme.text3, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                                }
                                if trained[i] {
                                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.onAccent)
                                }
                            }
                            .frame(height: 38)
                            Text([L("Пн"), L("Вт"), L("Ср"), L("Чт"), L("Пт"), L("Сб"), L("Вс")][i]).font(F.caption)
                                .foregroundStyle(isToday ? Theme.text : Theme.text3)
                        }
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { tab = 2 }
    }

    // MARK: Weight

    private var weightCard: some View {
        let weights = Array(store.sortedWeights.suffix(14))
        let change = store.currentWeight - store.startWeight
        return Card {
            HStack(alignment: .center, spacing: S.m) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Вес")).font(F.sub).foregroundStyle(Theme.text2)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(fmt(Units.w(store.currentWeight), 1)).font(F.number(28))
                        Text(Units.weightUnit).font(F.sub).foregroundStyle(Theme.text2)
                    }
                    if weights.count > 1 {
                        Text(LF("{0}{1} с начала", "\(change > 0 ? "+" : "")", Units.weight(change)))
                            .font(F.caption).foregroundStyle(changeColor(change))
                    }
                }
                Spacer(minLength: 0)
                if weights.count > 1 {
                    let minY = (weights.map(\.kg).min() ?? 0) - 0.5
                    let maxY = (weights.map(\.kg).max() ?? 0) + 0.5
                    Chart(weights) { w in
                        LineMark(x: .value("d", w.date), y: .value("kg", w.kg))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(Theme.accent)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                    .chartXAxis(.hidden).chartYAxis(.hidden)
                    .chartYScale(domain: minY...maxY)
                    .frame(width: 130, height: 48)
                } else {
                    Button { showWeight = true } label: {
                        Text(L("Взвеситься")).font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { tab = 3 }
    }

    private func changeColor(_ change: Double) -> Color {
        if abs(change) < 0.05 { return Theme.text2 }
        switch store.db.profile.goal {
        case .lose: return change < 0 ? Theme.good : Theme.bad
        case .gain: return change > 0 ? Theme.good : Theme.bad
        case .maintain: return abs(change) < 1 ? Theme.good : Theme.fat
        }
    }

    // MARK: Week kcal

    private struct DayKcal: Identifiable {
        var id: Date { date }
        let date: Date
        let kcal: Double
    }

    private var weekCard: some View {
        let days: [DayKcal] = (0..<7).reversed().map { i in
            let d = Date().adding(days: -i).startOfDay
            return DayKcal(date: d, kcal: store.totals(on: d).kcal)
        }
        let goal = store.calorieGoal
        let eaten = days.filter { $0.kcal > 0 }.map(\.kcal)
        let avg = eaten.isEmpty ? 0 : eaten.reduce(0, +) / Double(eaten.count)
        return Card {
            VStack(alignment: .leading, spacing: S.m) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L("Калории за неделю")).font(F.headline)
                    Spacer()
                    Text(LF("в среднем {0}", "\(fmt(avg))")).font(F.sub).foregroundStyle(Theme.text2)
                }
                Chart {
                    ForEach(days) { d in
                        BarMark(x: .value(L("День"), d.date, unit: .day), y: .value(L("ккал"), d.kcal), width: .ratio(0.5))
                            .foregroundStyle(d.kcal > goal * 1.05 ? Theme.bad : Theme.accent)
                            .cornerRadius(4)
                    }
                    RuleMark(y: .value(L("Цель"), goal))
                        .foregroundStyle(Theme.text3)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine().foregroundStyle(Theme.stroke)
                        AxisValueLabel().foregroundStyle(Theme.text3)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated)).foregroundStyle(Theme.text2)
                    }
                }
                .frame(height: 150)
            }
        }
    }
}


/// Three concentric progress rings: food, protein, steps.
struct TripleRings: View {
    var values: [Double]
    var colors: [Color]
    @State private var shown = false

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            let w = side * 0.105
            ZStack {
                ForEach(0..<min(values.count, colors.count), id: \.self) { i in
                    let inset = CGFloat(i) * (w + side * 0.025)
                    ZStack {
                        Circle().stroke(colors[i].opacity(0.16), lineWidth: w)
                        Circle()
                            .trim(from: 0, to: shown ? CGFloat(min(max(values[i], 0.002), 1)) : 0.002)
                            .stroke(colors[i], style: StrokeStyle(lineWidth: w, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .padding(inset + w / 2)
                }
            }
            .frame(width: side, height: side)
            .animation(Motion.smooth.delay(Motion.reduce ? 0 : 0.15), value: shown)
            .animation(Motion.smooth, value: values)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { shown = true }
        .accessibilityElement()
        .accessibilityLabel(LF("Еда {0} процентов нормы", "\(Int(min(values.first ?? 0, 9.99) * 100))"))
    }
}
