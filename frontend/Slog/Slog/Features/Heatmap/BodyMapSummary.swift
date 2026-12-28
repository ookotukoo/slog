import Foundation

/// Уровни нагрузки по регионам схемы тела.
struct BodyMapSummary: Equatable {
    let levels: [BodyRegionId: HeatmapColorLevel]
    /// Сколько регионов есть в ответе сервера (группы с ненулевой нагрузкой).
    let affectedCount: Int

    static let totalCount = BodyRegionId.allCases.count

    /// Группы без нагрузки бэкенд не присылает — их регион серый; неизвестные id на схему не попадают.
    init(groups: [MuscleGroupLoad]) {
        var coefficients: [BodyRegionId: Double] = [:]
        for group in groups {
            guard let region = BodyRegionId(muscleGroupId: group.id) else { continue }
            coefficients[region] = max(coefficients[region] ?? 0, group.coefficient)
        }
        levels = coefficients.mapValues(HeatmapVM.colorLevel(for:))
        affectedCount = coefficients.count
    }

    static let empty = BodyMapSummary(groups: [])

    func level(for region: BodyRegionId) -> HeatmapColorLevel {
        levels[region] ?? .minimal
    }

    var accessibilityLabel: String {
        String(localized: "heatmap.body_map.a11y.label", defaultValue: "Схема нагрузки по мышцам за 7 дней")
    }

    var accessibilityValue: String {
        String(localized: "heatmap.body_map.a11y.value", defaultValue: "Затронуто групп: \(affectedCount) из \(Self.totalCount)")
    }
}
