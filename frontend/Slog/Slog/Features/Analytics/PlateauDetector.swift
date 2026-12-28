import Foundation

nonisolated enum TrendStatus: Sendable, Equatable {
    case progress
    case plateau
    case stagnation
    case regress
    case insufficientData

    /// Текст баннера-рекомендации; для `.insufficientData` баннера нет.
    var bannerMessage: String? {
        switch self {
        case .progress:
            return String(localized: "analytics.banner.progress")
        case .plateau:
            return String(localized: "analytics.banner.plateau")
        case .stagnation:
            return String(localized: "analytics.banner.stagnation")
        case .regress:
            return String(localized: "analytics.banner.regress")
        case .insufficientData:
            return nil
        }
    }
}

/// Классификация по тренду e1RM; тренд session_load различает плато и стагнацию,
/// когда сила стоит в пределах ±порога.
nonisolated struct PlateauDetector: Sendable {
    var e1rmThresholdPctPerWeek = AppConfig.plateauE1RMThresholdPctPerWeek
    var loadThresholdPctPerWeek = AppConfig.plateauLoadThresholdPctPerWeek
    var minDataPoints = AppConfig.minDataPointsForTrend
    var minRSquared = AppConfig.minRSquaredForTrend

    func detect(
        e1rmSlopePctPerWeek: Double?,
        e1rmRSquared: Double?,
        loadSlopePctPerWeek: Double?,
        e1rmPointCount: Int
    ) -> TrendStatus {
        guard e1rmPointCount >= minDataPoints,
              let e1rmSlope = e1rmSlopePctPerWeek,
              let rSquared = e1rmRSquared,
              rSquared >= minRSquared else {
            return .insufficientData
        }
        if e1rmSlope > e1rmThresholdPctPerWeek { return .progress }
        if e1rmSlope < -e1rmThresholdPctPerWeek { return .regress }
        if let loadSlope = loadSlopePctPerWeek, loadSlope > loadThresholdPctPerWeek {
            return .plateau
        }
        return .stagnation
    }
}
