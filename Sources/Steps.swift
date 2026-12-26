import SwiftUI
import CoreMotion
import Charts

/// Step counter from the iPhone motion coprocessor (same data the Health app shows for the phone).
final class StepsManager: ObservableObject {
    private let pedometer = CMPedometer()
    @Published var today: Double = 0
    @Published var distanceKm: Double = 0
    @Published var denied = false
    let available = CMPedometer.isStepCountingAvailable()
    private var live = false

    func refresh(store: Store) {
        guard available else { return }
        if CMPedometer.authorizationStatus() == .denied || CMPedometer.authorizationStatus() == .restricted {
            denied = true
            return
        }
        let cal = Calendar.current
        for i in 0..<7 {
            let start = cal.startOfDay(for: Date().adding(days: -i))
            let end = i == 0 ? Date() : start.adding(days: 1)
            pedometer.queryPedometerData(from: start, to: end) { [weak self] data, error in
                DispatchQueue.main.async {
                    if let error = error as NSError?, error.code == Int(CMErrorMotionActivityNotAuthorized.rawValue) {
                        self?.denied = true
                        return
                    }
                    guard let data else { return }
                    let steps = data.numberOfSteps.doubleValue
                    store.setSteps(steps, for: start)
                    if i == 0 {
                        self?.denied = false
                        self?.today = steps
                        self?.distanceKm = (data.distance?.doubleValue ?? 0) / 1000
                    }
                }
            }
        }
        fillBouts(store: store)
        startLive(store: store)
    }

    /// Steps inside each effort: tells walking and running from lifting, heat or stress, and keeps steps from counting twice.
    private func fillBouts(store: Store) {
        let cal = Calendar.current
        for i in 0..<7 {
            let day = cal.startOfDay(for: Date().adding(days: -i)), key = Store.hrDayKey(day)
            for b in store.db.hr?[key]?.bouts ?? [] where b.steps == nil {
                let a = day.addingTimeInterval(Double(b.start) * 60), z = day.addingTimeInterval(Double(b.end) * 60)
                guard z < Date() else { continue }
                pedometer.queryPedometerData(from: a, to: z) { data, _ in
                    guard let n = data?.numberOfSteps.doubleValue else { return }
                    DispatchQueue.main.async { store.setBoutSteps(key, start: b.start, end: b.end, steps: n) }
                }
            }
        }
    }

    private func startLive(store: Store) {
        guard !live else { return }
        live = true
        let start = Calendar.current.startOfDay(for: Date())
        pedometer.startUpdates(from: start) { [weak self] data, _ in
            guard let data else { return }
            DispatchQueue.main.async {
                guard Calendar.current.isDate(start, inSameDayAs: Date()) else { return }
                let steps = data.numberOfSteps.doubleValue
                // redraw at most every ~25 steps — live updates otherwise re-render the whole app
                guard let self, abs(steps - self.today) >= 25 else { return }
                self.today = steps
                self.distanceKm = (data.distance?.doubleValue ?? 0) / 1000
                store.setSteps(steps, for: start)
            }
        }
    }

    func stop() {
        pedometer.stopUpdates()
        live = false
    }
}

struct StepsCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var steps: StepsManager
    var onTap: () -> Void

    var body: some View {
        let value = max(steps.today, store.steps(on: Date()))
        let goal = store.stepsGoal
        return Card {
            HStack(spacing: S.m) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Шаги")).font(F.sub).foregroundStyle(Theme.text2)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(fmt(value)).font(F.number(28)).contentTransition(.numericText())
                        Text(LF("из {0}", "\(fmt(goal))")).font(F.sub).foregroundStyle(Theme.text3)
                    }
                    Text(steps.denied ? L("Нет доступа к движению — открой настройки")
                         : LF("{0} · {1} ккал", Units.distance(steps.distanceKm), "\(fmt(store.stepsKcal(on: Date())))"))
                        .font(F.caption).foregroundStyle(steps.denied ? Theme.fat : Theme.text2)
                }
                Spacer(minLength: 0)
                ZStack {
                    RingView(progress: value / goal, colors: [Theme.carbs], lineWidth: 8)
                    Image(systemName: "figure.walk").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.carbs)
                }
                .frame(width: 60, height: 60)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

struct StepsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var steps: StepsManager
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Calendar.current.startOfDay(for: Date())
    @State private var range = 7

    private struct Day: Identifiable {
        var id: Date { date }
        let date: Date
        let steps: Double
    }

    private func value(_ d: Date) -> Double {
        d.isSameDay(Date()) ? max(steps.today, store.steps(on: d)) : store.steps(on: d)
    }

    var body: some View {
        let cal = Calendar.current
        let days: [Day] = (0..<range).reversed().map { i in
            let d = cal.startOfDay(for: Date().adding(days: -i))
            return Day(date: d, steps: value(d))
        }
        let withData = days.filter { $0.steps > 0 }
        let avg = withData.isEmpty ? 0 : withData.map(\.steps).reduce(0, +) / Double(withData.count)
        let sel = value(selected)
        let kcal = (sel * store.currentWeight * 0.0005).rounded()
        let km = selected.isSameDay(Date()) && steps.distanceKm > 0 ? steps.distanceKm : sel * 0.00075
        return NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    DateNavigator(date: $selected)

                    Card(padding: 22) {
                        VStack(spacing: 16) {
                            ZStack {
                                RingView(progress: sel / store.stepsGoal, colors: [Theme.carbs], lineWidth: 14)
                                VStack(spacing: 2) {
                                    Text(fmt(sel))
                                        .font(.system(size: 34, weight: .bold))
                                        .contentTransition(.numericText())
                                    Text(LF("из {0}", "\(fmt(store.stepsGoal))")).font(.caption).foregroundStyle(Theme.text2)
                                }
                            }
                            .frame(width: 170, height: 170)
                            HStack(spacing: 0) {
                                stat(fmt(Units.imperial ? km * 0.621371 : km, 1), Units.imperial ? L("мили") : L("км"))
                                stat(fmt(kcal), L("ккал"))
                                stat(sel >= store.stepsGoal ? L("да") : "\(Int(min(sel / store.stepsGoal, 1) * 100))%", L("цель"))
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text(L("История")).font(.headline)
                                Spacer()
                                Picker("", selection: $range) {
                                    Text(L("7 дней")).tag(7)
                                    Text(L("30 дней")).tag(30)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 170)
                            }
                            Chart {
                                ForEach(days) { d in
                                    BarMark(x: .value(L("День"), d.date, unit: .day), y: .value(L("Шаги"), d.steps))
                                        .foregroundStyle(d.date.isSameDay(selected) ? Theme.accent
                                                         : (d.steps >= store.stepsGoal ? Theme.carbs : Theme.water.opacity(0.75)))
                                        .cornerRadius(4)
                                }
                                RuleMark(y: .value(L("Цель"), store.stepsGoal))
                                    .foregroundStyle(Theme.ink.opacity(0.35))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            }
                            .chartXAxis {
                                AxisMarks(values: .stride(by: .day, count: range == 7 ? 1 : 7)) { _ in
                                    AxisValueLabel(format: range == 7 ? .dateTime.weekday(.abbreviated) : .dateTime.day().month(.abbreviated))
                                        .foregroundStyle(Theme.text2)
                                }
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading) { _ in
                                    AxisGridLine().foregroundStyle(Theme.ink.opacity(0.05))
                                    AxisValueLabel().foregroundStyle(Theme.text3)
                                }
                            }
                            .chartOverlay { proxy in
                                GeometryReader { g in
                                    Rectangle().fill(.clear).contentShape(Rectangle())
                                        .onTapGesture { loc in
                                            let x = loc.x - g[proxy.plotAreaFrame].origin.x
                                            if let d: Date = proxy.value(atX: x) {
                                                haptic()
                                                withAnimation { selected = cal.startOfDay(for: min(d, Date())) }
                                            }
                                        }
                                }
                            }
                            .frame(height: 180)
                            Text(LF("В среднем {0} шагов в день", "\(fmt(avg))")).font(.caption).foregroundStyle(Theme.text2)
                        }
                    }

                    Card(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(days.reversed().enumerated()), id: \.element.id) { idx, d in
                                Button {
                                    haptic()
                                    withAnimation { selected = d.date }
                                } label: {
                                    HStack(spacing: 12) {
                                        Circle().fill(d.steps >= store.stepsGoal ? Theme.carbs : (d.steps > 0 ? Theme.water : Theme.card2))
                                            .frame(width: 10, height: 10)
                                        Text(DF.dayTitle(d.date)).foregroundStyle(Theme.text)
                                        Spacer()
                                        Text(d.steps > 0 ? fmt(d.steps) : "—")
                                            .font(.body.weight(.semibold)).foregroundStyle(d.steps > 0 ? Theme.text : Theme.text3)
                                        if d.date.isSameDay(selected) {
                                            Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.accent)
                                        }
                                    }
                                    .padding(.horizontal, 18).padding(.vertical, 13)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if idx < days.count - 1 { Rectangle().fill(Theme.stroke).frame(height: 0.5).padding(.leading, 40) }
                            }
                        }
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle(L("Шаги идут в «Сожжено»"), isOn: Binding(
                                get: { store.db.profile.countSteps != false },
                                set: { store.db.profile.countSteps = $0 }))
                            Text(L("Калории от шагов прибавляются к дневному лимиту еды. iPhone хранит шаги за последние 7 дней — более старые дни берутся из того, что приложение уже успело сохранить."))
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                    }

                    if steps.denied {
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                Label(L("Нет доступа к «Движению и фитнесу»"), systemImage: "exclamationmark.triangle.fill")
                                    .font(.headline).foregroundStyle(Theme.fat)
                                Text(L("Открой Настройки → Flante → включи «Движение и фитнес».")).font(.subheadline)
                                Button(L("Открыть настройки")) {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                                }
                            }
                        }
                    } else if !steps.available {
                        Card { Text(L("Этот iPhone не умеет считать шаги.")).font(.subheadline) }
                    }
                }
                .padding(20)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(L("Шаги"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } }
            }
            .onAppear { steps.refresh(store: store) }
            .onChange(of: selected) { d in
                if d > Date() { selected = Calendar.current.startOfDay(for: Date()) }
            }
        }
    }

    private func stat(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.system(size: 20, weight: .bold))
            Text(t).font(.caption).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
    }
}
