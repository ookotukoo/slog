import Foundation

/// `CalendarSessionLoad` — нагрузка за день (сумма по всем тренировкам дня, AU).
nonisolated struct SessionLoadRecord: Decodable, Sendable, Equatable {
    let date: Date
    /// В контракте `int`; храним `Double`, чтобы ряд шёл в регрессию и на график без конверсий.
    let sessionLoad: Double

    init(date: Date, sessionLoad: Double) {
        self.date = date
        self.sessionLoad = sessionLoad
    }

    private enum CodingKeys: String, CodingKey {
        case date, sessionLoad
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try JSONCoding.decodeDate(container, forKey: .date)
        sessionLoad = try container.decode(Double.self, forKey: .sessionLoad)
    }
}
