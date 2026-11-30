import Foundation

/// `E1RMSchema` — дневной e1RM по упражнению.
nonisolated struct E1RMRecord: Codable, Sendable, Equatable, Identifiable {
    let id: Int
    let date: Date
    let userId: Int
    let exerciseId: Int
    /// В `/analytics/e1rm/` — абсолютное значение (кг), в `progress` — прирост к прошлому максимуму.
    let e1rmDaily: Double

    init(id: Int, date: Date, userId: Int, exerciseId: Int, e1rmDaily: Double) {
        self.id = id
        self.date = date
        self.userId = userId
        self.exerciseId = exerciseId
        self.e1rmDaily = e1rmDaily
    }

    private enum CodingKeys: String, CodingKey {
        case id, date, userId, exerciseId, e1rmDaily
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        date = try JSONCoding.decodeDate(container, forKey: .date)
        userId = try container.decode(Int.self, forKey: .userId)
        exerciseId = try container.decode(Int.self, forKey: .exerciseId)
        e1rmDaily = try container.decode(Double.self, forKey: .e1rmDaily)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(JSONCoding.string(from: date, format: .day), forKey: .date)
        try container.encode(userId, forKey: .userId)
        try container.encode(exerciseId, forKey: .exerciseId)
        try container.encode(e1rmDaily, forKey: .e1rmDaily)
    }
}
