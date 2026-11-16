import Foundation
import ActivityKit
import AppIntents

/// Live Activity shown on the lock screen and in the Dynamic Island during a workout.
struct WorkoutActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var exercise: String
        var setIndex: Int        // 1-based set being performed
        var setCount: Int
        var nextText: String     // "Дальше подход 2, повторений: 12"
        var restEnd: Date?       // set while resting
        var startedAt: Date
        var finished: Bool
    }

    var title: String
    var accent: String   // blue / green / red
}

/// «Подход выполнен» button on the lock screen (iOS 17+). Runs inside the app process.
@available(iOS 17.0, *)
struct CompleteSetIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Подход выполнен"
    static var description = IntentDescription("Отмечает текущий подход выполненным")

    init() {}

    func perform() async throws -> some IntentResult {
        #if FLANTE_APP
        await WorkoutSession.shared.completeSet()
        #endif
        return .result()
    }
}
