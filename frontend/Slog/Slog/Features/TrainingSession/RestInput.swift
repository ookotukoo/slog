import Foundation

/// Черновик ввода отдыха ММ:СС: в подход попадает только по «Готово».
nonisolated struct RestInput: Equatable, Sendable {
    static let range = 0...59

    var minutes: Int
    var seconds: Int

    init(minutes: Int, seconds: Int) {
        self.minutes = minutes
        self.seconds = seconds
    }

    /// Больше 59:59 поле показать не может — упираемся в максимум.
    init(totalSeconds: Int) {
        let total = min(max(0, totalSeconds), ActiveTrainingVM.maxRestSeconds)
        self.init(minutes: total / 60, seconds: total % 60)
    }

    var totalSeconds: Int { minutes * 60 + seconds }

    /// Бэкенд не принимает `rest = 0`.
    var isValid: Bool {
        Self.range.contains(minutes) && Self.range.contains(seconds) && totalSeconds >= 1
    }
}
