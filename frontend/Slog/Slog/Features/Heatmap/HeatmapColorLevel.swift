import SwiftUI

/// Уровень нагрузки группы мышц за 7 дней.
enum HeatmapColorLevel: Equatable, CaseIterable {
    case minimal
    case light
    case medium
    case high

    /// Границы: нижняя включается, верхняя нет — `[0, 5)`, `[5, 10)`, `[10, 20)`, `[20, ∞)`.
    init(load: Double) {
        switch load {
        case Double(AppConfig.heatmapHighThreshold)...:
            self = .high
        case Double(AppConfig.heatmapMediumThreshold)...:
            self = .medium
        case Double(AppConfig.heatmapLightThreshold)...:
            self = .light
        default:
            self = .minimal
        }
    }

    var title: String {
        switch self {
        case .minimal: String(localized: "heatmap.level.minimal")
        case .light: String(localized: "heatmap.level.light")
        case .medium: String(localized: "heatmap.level.medium")
        case .high: String(localized: "heatmap.level.high")
        }
    }

    var tint: Color {
        switch self {
        case .minimal: .gray
        case .light: .blue
        case .medium: .green
        case .high: .red
        }
    }
}
