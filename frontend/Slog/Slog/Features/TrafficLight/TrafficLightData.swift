import Foundation

/// Ответ `GET /analytics/acwr/`. Готового уровня бэкенд не отдаёт — только число (контракт п. 26).
nonisolated struct TrafficLightData: Sendable, Equatable {
    /// `nil` — нет данных для расчёта.
    let ratio: Double?

    static let noData = TrafficLightData(ratio: nil)

    /// `null` и `0` из ответа — «нет данных», а не уровень «недостаточно нагрузки».
    init(ratio: Double?) {
        self.ratio = ratio.flatMap { $0 > 0 ? $0 : nil }
    }

    var level: TrafficLightLevel {
        ratio.map(TrafficLightLevel.from(ratio:)) ?? .noData
    }
}
