import Foundation

/// Длительность для пикера ЧЧ:ММ:СС.
nonisolated struct DurationParts: Equatable, Sendable {
    static let hourRange = 0...23
    static let minuteRange = 0...59
    static let secondRange = 0...59

    var hours: Int
    var minutes: Int
    var seconds: Int

    init(hours: Int, minutes: Int, seconds: Int) {
        self.hours = hours.clamped(to: Self.hourRange)
        self.minutes = minutes.clamped(to: Self.minuteRange)
        self.seconds = seconds.clamped(to: Self.secondRange)
    }

    /// Больше 23:59:59 пикер показать не может — упираемся в максимум.
    init(totalSeconds: Int) {
        let total = min(max(0, totalSeconds), 23 * 3600 + 59 * 60 + 59)
        self.init(hours: total / 3600, minutes: total % 3600 / 60, seconds: total % 60)
    }

    var totalSeconds: Int { hours * 3600 + minutes * 60 + seconds }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
