import SwiftUI

/// Зона ACWR. Пороги — `AppConfig` (бэкенд отдаёт только число, контракт п. 26).
enum TrafficLightLevel: Equatable, CaseIterable {
    case undertrained
    case optimal
    case caution
    case highRisk
    case noData

    /// Нижняя граница зоны включается, верхняя нет: `[0, 0.8)`, `[0.8, 1.3)`, `[1.3, 1.5)`, `[1.5, ∞)`.
    nonisolated static func from(ratio: Double) -> TrafficLightLevel {
        switch ratio {
        case AppConfig.acwrCautionUpperThreshold...:
            .highRisk
        case AppConfig.acwrOptimalUpperThreshold...:
            .caution
        case AppConfig.acwrUndertrainedThreshold...:
            .optimal
        default:
            .undertrained
        }
    }

    var color: Color {
        switch self {
        case .undertrained: .blue
        case .optimal: .green
        case .caution: .yellow
        case .highRisk: .red
        case .noData: .gray
        }
    }

    var systemImage: String {
        switch self {
        case .undertrained: "arrow.down.circle.fill"
        case .optimal: "checkmark.circle.fill"
        case .caution: "exclamationmark.triangle.fill"
        case .highRisk: "exclamationmark.octagon.fill"
        case .noData: "questionmark.circle"
        }
    }

    var title: String {
        switch self {
        case .undertrained: String(localized: "traffic_light.level.undertrained")
        case .optimal: String(localized: "traffic_light.level.optimal")
        case .caution: String(localized: "traffic_light.level.caution")
        case .highRisk: String(localized: "traffic_light.level.high_risk")
        case .noData: String(localized: "traffic_light.level.no_data")
        }
    }

    /// Диапазон ACWR зоны — показываем, чтобы было видно, почему уровень именно такой.
    func range(locale: Locale = AppLocale.current) -> String? {
        let low = TrafficLightFormat.ratio(AppConfig.acwrUndertrainedThreshold, locale: locale)
        let optimalUpper = TrafficLightFormat.ratio(AppConfig.acwrOptimalUpperThreshold, locale: locale)
        let cautionUpper = TrafficLightFormat.ratio(AppConfig.acwrCautionUpperThreshold, locale: locale)
        switch self {
        case .undertrained: return String(localized: "traffic_light.range.below", defaultValue: "\(low)")
        case .optimal: return String(localized: "traffic_light.range.between", defaultValue: "\(low) \(optimalUpper)")
        case .caution: return String(localized: "traffic_light.range.between", defaultValue: "\(optimalUpper) \(cautionUpper)")
        case .highRisk: return String(localized: "traffic_light.range.above", defaultValue: "\(cautionUpper)")
        case .noData: return nil
        }
    }

    var explanation: String {
        switch self {
        case .undertrained:
            String(localized: "traffic_light.explanation.undertrained")
        case .optimal:
            String(localized: "traffic_light.explanation.optimal")
        case .caution:
            String(localized: "traffic_light.explanation.caution")
        case .highRisk:
            String(localized: "traffic_light.explanation.high_risk")
        case .noData:
            String(localized: "traffic_light.explanation.no_data")
        }
    }

    var recommendation: String {
        switch self {
        case .undertrained:
            String(localized: "traffic_light.recommendation.undertrained")
        case .optimal:
            String(localized: "traffic_light.recommendation.optimal")
        case .caution:
            String(localized: "traffic_light.recommendation.caution")
        case .highRisk:
            String(localized: "traffic_light.recommendation.high_risk")
        case .noData:
            String(localized: "traffic_light.recommendation.no_data")
        }
    }
}
