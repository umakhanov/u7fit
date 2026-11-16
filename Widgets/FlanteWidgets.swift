import WidgetKit
import SwiftUI
import ActivityKit
import AppIntents

@main
struct FlanteWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
    }
}

private let cream = Color(red: 0.953, green: 0.922, blue: 0.827)

private func accent(_ name: String) -> Color {
    switch name {
    case "green": return Color(red: 0.12, green: 0.76, blue: 0.49)
    case "red": return Color(red: 0.898, green: 0.2, blue: 0.227)
    default: return Color(red: 0.267, green: 0.475, blue: 1.0)
    }
}

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.92))
                .activitySystemActionForegroundColor(cream)
        } dynamicIsland: { context in
            let a = accent(context.attributes.accent)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .font(.title3.weight(.bold)).foregroundStyle(a)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(context.state.exercise).font(.headline).foregroundStyle(cream).lineLimit(1)
                            Text("\(context.state.setIndex) / \(context.state.setCount)").font(.caption).foregroundStyle(cream.opacity(0.6))
                        }
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(state: context.state)
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(a)
                        .frame(maxWidth: 110, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        Text(context.state.nextText).font(.caption).foregroundStyle(cream.opacity(0.65))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        DoneButton(state: context.state, accent: a)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "figure.strengthtraining.traditional").foregroundStyle(a)
            } compactTrailing: {
                TimerText(state: context.state)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(a)
                    .frame(width: 46)
            } minimal: {
                Image(systemName: "figure.strengthtraining.traditional").foregroundStyle(a)
            }
            .keylineTint(a)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        let a = accent(context.attributes.accent)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.title2.weight(.bold)).foregroundStyle(a)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.title.uppercased())
                        .font(.system(size: 11, weight: .heavy)).kerning(1.5)
                        .foregroundStyle(cream.opacity(0.7)).lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(context.state.exercise).font(.title3.weight(.semibold)).foregroundStyle(cream).lineLimit(1)
                        Text("\(context.state.setIndex) / \(context.state.setCount)").font(.subheadline).foregroundStyle(cream.opacity(0.55))
                    }
                }
                Spacer(minLength: 6)
                TimerText(state: context.state)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(a)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120, alignment: .trailing)
            }
            Text(context.state.nextText).font(.subheadline).foregroundStyle(cream.opacity(0.6))
            DoneButton(state: context.state, accent: a)
        }
        .padding(16)
    }
}

/// Counts down the rest timer, or counts up the workout time.
private struct TimerText: View {
    let state: WorkoutActivityAttributes.ContentState
    var body: some View {
        if let end = state.restEnd, end > Date() {
            Text(timerInterval: Date()...end, countsDown: true)
        } else {
            Text(timerInterval: state.startedAt...Date.distantFuture, countsDown: false)
        }
    }
}

private struct DoneButton: View {
    let state: WorkoutActivityAttributes.ContentState
    let accent: Color

    var body: some View {
        if state.finished {
            label("Тренировка завершена 🎉")
        } else if #available(iOS 17.0, *) {
            Button(intent: CompleteSetIntent()) {
                label("Подход \(state.setIndex) выполнен")
            }
            .buttonStyle(.plain)
        } else {
            label("Подход \(state.setIndex)")
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Capsule().fill(accent))
    }
}
