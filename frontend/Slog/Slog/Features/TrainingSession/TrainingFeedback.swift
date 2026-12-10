import UIKit

/// Haptics сессии; в тестах подменяется на запись вызовов.
struct TrainingFeedback {
    var setCompleted: @MainActor () -> Void
    var saveSucceeded: @MainActor () -> Void
    var saveFailed: @MainActor () -> Void

    static var live: TrainingFeedback {
        TrainingFeedback(
            setCompleted: { HapticEngine.impact(.medium) },
            saveSucceeded: { HapticEngine.success() },
            saveFailed: { HapticEngine.error() }
        )
    }
}
