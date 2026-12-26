import SwiftUI
import Charts

struct WeightView: View {
    @EnvironmentObject var store: Store
    @State private var range = 30
    @State private var showAdd = false

    private var data: [WeightEntry] {
        let all = store.sortedWeights
        if range == 0 { return all }
        let from = Date().adding(days: -range)
        return all.filter { $0.date >= from }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 14) {
                        summary
                        chartCard
                        bmiCard
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section(header: FormHeader(L("История"))) {
                    let list = Array(store.sortedWeights.reversed())
                    if list.isEmpty {
                        Text(L("Записей пока нет")).foregroundStyle(Theme.text2)
                    }
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, w in
                        let prev = i + 1 < list.count ? list[i + 1].kg : nil
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(DF.dayTitle(w.date)).font(.subheadline.weight(.semibold))
                                Text(DF.string(w.date, "EEEE, HH:mm")).font(.caption).foregroundStyle(Theme.text2)
                            }
                            Spacer()
                            if let prev {
                                let d = w.kg - prev
                                HStack(spacing: 2) {
                                    Image(systemName: d > 0 ? "arrow.up.right" : (d < 0 ? "arrow.down.right" : "equal"))
                                    Text("\(d > 0 ? "+" : "")\(fmt(Units.w(d), 1))")
                                }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(diffColor(d))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(diffColor(d).opacity(0.14)))
                            }
                            Text(Units.weight(w.kg)).font(.headline).frame(minWidth: 80, alignment: .trailing)
                        }
                    }
                    .onDelete { idx in
                        for i in idx { store.deleteWeight(list[i].id) }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .darkForm()
            .navigationTitle(L("Вес"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Theme.accent)
                    }
                }
            }
            .sheet(isPresented: $showAdd) { AddWeightSheet().environmentObject(store) }
        }
    }

    private func diffColor(_ d: Double) -> Color {
        if abs(d) < 0.05 { return Theme.text2 }
        switch store.db.profile.goal {
        case .lose: return d < 0 ? Theme.good : Theme.bad
        case .gain: return d > 0 ? Theme.good : Theme.bad
        case .maintain: return Theme.fat
        }
    }

    private var summary: some View {
        let current = store.currentWeight
        let change = current - store.startWeight
        let goal = store.db.profile.goalWeight
        let toGoal = goal - current
        let total = abs(goal - store.startWeight)
        let done = total > 0 ? 1 - abs(toGoal) / total : 1
        return Card(padding: 20) {
            VStack(spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(fmt(Units.w(current), 1)).font(.system(size: 52, weight: .bold))
                        .foregroundStyle(Theme.accentGradient)
                    Text(Units.weightUnit).font(.title3).foregroundStyle(Theme.text2)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(L("за всё время")).font(.caption).foregroundStyle(Theme.text2)
                        Text((change > 0 ? "+" : "") + Units.weight(change)).font(.headline).foregroundStyle(diffColor(change))
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(LF("Старт {0}", "\(fmt(Units.w(store.startWeight), 1))")).font(.caption).foregroundStyle(Theme.text2)
                        Spacer()
                        Text(LF("Цель {0}", "\(fmt(Units.w(goal), 1))")).font(.caption).foregroundStyle(Theme.text2)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.ink.opacity(0.07))
                            Capsule().fill(Theme.accentGradient)
                                .frame(width: max(8, geo.size.width * CGFloat(min(max(done, 0), 1))))
                        }
                    }
                    .frame(height: 10)
                    Text(abs(toGoal) < 0.1 ? L("Цель достигнута") : LF("До цели: {0}", Units.weight(abs(toGoal))))
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
    }

    private var chartCard: some View {
        let pts = data
        let goal = store.db.profile.goalWeight
        let values = pts.map(\.kg) + [goal]
        let minY = ((values.min() ?? 60) - 1).rounded(.down)
        let maxY = ((values.max() ?? 80) + 1).rounded(.up)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                Picker(L("Период"), selection: $range) {
                    Text(L("7 дн")).tag(7)
                    Text(L("30 дн")).tag(30)
                    Text(L("90 дн")).tag(90)
                    Text(L("Всё")).tag(0)
                }
                .pickerStyle(.segmented)

                if pts.count < 2 {
                    VStack(spacing: 8) {
                        Image(systemName: "chart.xyaxis.line").font(.largeTitle).foregroundStyle(Theme.text3)
                        Text(L("Добавь хотя бы 2 взвешивания, чтобы увидеть график")).font(.caption).foregroundStyle(Theme.text2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 180)
                } else {
                    Chart {
                        ForEach(pts) { w in
                            AreaMark(x: .value(L("Дата"), w.date),
                                     yStart: .value("min", minY),
                                     yEnd: .value(L("Вес"), w.kg))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.45), Theme.accent.opacity(0.0)],
                                                                startPoint: .top, endPoint: .bottom))
                            LineMark(x: .value(L("Дата"), w.date), y: .value(L("Вес"), w.kg))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(Theme.accentGradient)
                                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                            PointMark(x: .value(L("Дата"), w.date), y: .value(L("Вес"), w.kg))
                                .foregroundStyle(Theme.text)
                                .symbolSize(28)
                        }
                        RuleMark(y: .value(L("Цель"), goal))
                            .foregroundStyle(Theme.good.opacity(0.7))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text(L("цель")).font(.caption2).foregroundStyle(Theme.good)
                            }
                    }
                    .chartYScale(domain: minY...maxY)
                    .chartYAxis {
                        AxisMarks(position: .leading) { _ in
                            AxisGridLine().foregroundStyle(Theme.ink.opacity(0.05))
                            AxisValueLabel().foregroundStyle(Theme.text3)
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Theme.text3)
                        }
                    }
                    .frame(height: 200)
                }
            }
        }
    }

    private var bmiCard: some View {
        let (label, color) = store.bmiCategory
        let pos = min(max((store.bmi - 15) / (35 - 15), 0), 1)
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("Индекс массы тела")).font(.headline)
                    Spacer()
                    Text(fmt(store.bmi, 1)).font(.title3.weight(.heavy))
                    Text(label).font(.caption.weight(.bold)).foregroundStyle(color)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(color.opacity(0.15)))
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        LinearGradient(colors: [Theme.water, Theme.good, Theme.fat, Theme.bad], startPoint: .leading, endPoint: .trailing)
                            .clipShape(Capsule())
                            .frame(height: 8)
                        Circle().fill(.white).frame(width: 16, height: 16)
                            .shadow(radius: 3)
                            .offset(x: geo.size.width * CGFloat(pos) - 8)
                    }
                }
                .frame(height: 16)
                Text(LF("Рост {0}", Units.height(store.db.profile.heightCm))).font(.caption).foregroundStyle(Theme.text2)
            }
        }
    }
}

struct AddWeightSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var kg: Double = 0
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 14) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            DecimalField(placeholder: "0", value: Units.weight($kg))
                                .font(.system(size: 56, weight: .bold))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 200)
                            Text(Units.weightUnit).font(.title2).foregroundStyle(Theme.text2)
                        }
                        HStack(spacing: 12) {
                            stepButton("−0,1") { kg = max(0, Units.kg(((Units.w(kg) - 0.1) * 10).rounded() / 10)) }
                            stepButton("+0,1") { kg = Units.kg(((Units.w(kg) + 0.1) * 10).rounded() / 10) }
                        }
                        let diff = kg - store.currentWeight
                        if !store.db.weights.isEmpty && kg > 0 {
                            Text(LF("{0}{1} к прошлому взвешиванию", "\(diff > 0 ? "+" : "")", Units.weight(diff)))
                                .font(.subheadline).foregroundStyle(Theme.text2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .listRowBackground(Color.clear)
                }
                Section {
                    DatePicker(L("Дата"), selection: $date, in: ...Date())
                }
                .listRowBackground(Theme.card)
                Section {
                    GradientButton(title: L("Сохранить"), icon: "checkmark") {
                        guard kg > 0 else { return }
                        store.addWeight(kg, date: date)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                    .opacity(kg > 0 ? 1 : 0.5)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
            .darkForm()
            .keyboardDoneButton()
            .navigationTitle(L("Взвешивание"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
            }
            .onAppear { if kg == 0 { kg = store.currentWeight } }
        }
        .presentationDetents([.medium, .large])
    }

    private func stepButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            action()
        } label: {
            Text(title).font(.headline).frame(width: 90, height: 40)
                .background(Capsule().fill(Theme.card2))
                .foregroundStyle(Theme.text)
        }
        .buttonStyle(.plain)
    }
}
