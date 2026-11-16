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
        startLive(store: store)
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
                self?.today = steps
                self?.distanceKm = (data.distance?.doubleValue ?? 0) / 1000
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
            HStack(spacing: 16) {
                ZStack {
                    RingView(progress: value / goal, colors: [Theme.carbs, Theme.water], lineWidth: 10)
                    Image(systemName: "figure.walk").font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.carbs)
                }
                .frame(width: 70, height: 70)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Шаги").font(.caption).foregroundStyle(Theme.text2)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(fmt(value)).font(.system(size: 26, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text("/ \(fmt(goal))").font(.caption).foregroundStyle(Theme.text3)
                    }
                    HStack(spacing: 10) {
                        Label(fmt(steps.distanceKm, 1) + " км", systemImage: "location.fill")
                        Label(fmt(store.stepsKcal(on: Date())) + " ккал", systemImage: "flame.fill")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.text2)
                    .labelStyle(CompactLabel())
                }
                Spacer(minLength: 0)
                if steps.denied || !steps.available {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.fat)
                } else {
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.text3)
                }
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

    private struct Day: Identifiable {
        let id = UUID()
        let label: String
        let steps: Double
    }

    var body: some View {
        let days: [Day] = (0..<7).reversed().map { i in
            let d = Date().adding(days: -i)
            return Day(label: DF.string(d, "EE"), steps: store.steps(on: d))
        }
        let avg = days.map(\.steps).reduce(0, +) / 7
        return NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Card(padding: 22) {
                        VStack(spacing: 14) {
                            ZStack {
                                RingView(progress: max(steps.today, store.steps(on: Date())) / store.stepsGoal,
                                         colors: [Theme.carbs, Theme.water, Theme.accent], lineWidth: 16)
                                VStack(spacing: 2) {
                                    Text(fmt(max(steps.today, store.steps(on: Date()))))
                                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                                    Text("из \(fmt(store.stepsGoal))").font(.caption).foregroundStyle(Theme.text2)
                                }
                            }
                            .frame(width: 170, height: 170)
                            HStack(spacing: 0) {
                                stat(fmt(steps.distanceKm, 1), "км")
                                stat(fmt(store.stepsKcal(on: Date())), "ккал")
                                stat(fmt(avg), "в среднем")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("За неделю").font(.headline)
                            Chart {
                                ForEach(days) { d in
                                    BarMark(x: .value("День", d.label), y: .value("Шаги", d.steps), width: .ratio(0.55))
                                        .foregroundStyle(d.steps >= store.stepsGoal
                                                         ? AnyShapeStyle(Theme.carbs.gradient)
                                                         : AnyShapeStyle(LinearGradient(colors: [Theme.water, Theme.accent], startPoint: .top, endPoint: .bottom)))
                                        .cornerRadius(6)
                                }
                                RuleMark(y: .value("Цель", store.stepsGoal))
                                    .foregroundStyle(Color.white.opacity(0.35))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading) { _ in
                                    AxisGridLine().foregroundStyle(Color.white.opacity(0.05))
                                    AxisValueLabel().foregroundStyle(Theme.text3)
                                }
                            }
                            .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.text2) } }
                            .frame(height: 180)
                        }
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle("Добавлять калории от шагов к «Сожжено»", isOn: Binding(
                                get: { store.db.profile.countSteps == true },
                                set: { store.db.profile.countSteps = $0 }))
                            Text("Если включить, калории от шагов увеличат дневной лимит еды. Выключено по умолчанию: обычная ходьба уже учтена в уровне активности профиля.")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                    }

                    if steps.denied {
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Нет доступа к «Движению и фитнесу»", systemImage: "exclamationmark.triangle.fill")
                                    .font(.headline).foregroundStyle(Theme.fat)
                                Text("Открой Настройки → U7 Fit → включи «Движение и фитнес».").font(.subheadline)
                                Button("Открыть настройки") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                                }
                            }
                        }
                    } else if !steps.available {
                        Card {
                            Text("Этот iPhone не умеет считать шаги.").font(.subheadline)
                        }
                    }
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Шаги")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
            .onAppear { steps.refresh(store: store) }
        }
        .preferredColorScheme(.dark)
    }

    private func stat(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.system(size: 20, weight: .heavy, design: .rounded))
            Text(t).font(.caption).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
    }
}
