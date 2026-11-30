import Foundation

/// `CalendarOutSchema` — сохранённая тренировка. Это же тело `PUT /calendar/{date}/{id}`:
/// сервер игнорирует `id`/`userId`/`date` и расчётные поля, пересчитывая их сам.
nonisolated struct Training: Codable, Sendable, Equatable, Identifiable {
    let id: Int
    let userId: Int
    /// День тренировки (`YYYY-MM-DD`), в локальной таймзоне.
    let date: Date
    let sRPE: Int
    /// Секунды.
    let time: Int
    let totalWeight: Double
    let maxWeight: Double
    let totalReps: Int
    let setsCount: Int
    /// `sRPE × (time // 60)`, считает бэкенд.
    let sessionLoad: Int
    let trainingDetails: [TrainingExercise]
    let comment: String

    init(
        id: Int,
        userId: Int,
        date: Date,
        sRPE: Int,
        time: Int,
        totalWeight: Double,
        maxWeight: Double,
        totalReps: Int,
        setsCount: Int,
        sessionLoad: Int,
        trainingDetails: [TrainingExercise],
        comment: String
    ) {
        self.id = id
        self.userId = userId
        self.date = date
        self.sRPE = sRPE
        self.time = time
        self.totalWeight = totalWeight
        self.maxWeight = maxWeight
        self.totalReps = totalReps
        self.setsCount = setsCount
        self.sessionLoad = sessionLoad
        self.trainingDetails = trainingDetails
        self.comment = comment
    }

    private enum CodingKeys: String, CodingKey {
        case id, userId, date, sRPE, time, totalWeight, maxWeight, totalReps, setsCount
        case sessionLoad, trainingDetails, comment
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        userId = try container.decode(Int.self, forKey: .userId)
        date = try JSONCoding.decodeDate(container, forKey: .date)
        sRPE = try container.decode(Int.self, forKey: .sRPE)
        time = try container.decode(Int.self, forKey: .time)
        totalWeight = try container.decode(Double.self, forKey: .totalWeight)
        maxWeight = try container.decode(Double.self, forKey: .maxWeight)
        totalReps = try container.decode(Int.self, forKey: .totalReps)
        setsCount = try container.decode(Int.self, forKey: .setsCount)
        sessionLoad = try container.decode(Int.self, forKey: .sessionLoad)
        trainingDetails = try container.decode([TrainingExercise].self, forKey: .trainingDetails)
        comment = try container.decode(String.self, forKey: .comment)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(userId, forKey: .userId)
        try container.encode(JSONCoding.string(from: date, format: .day), forKey: .date)
        try container.encode(sRPE, forKey: .sRPE)
        try container.encode(time, forKey: .time)
        try container.encode(totalWeight, forKey: .totalWeight)
        try container.encode(maxWeight, forKey: .maxWeight)
        try container.encode(totalReps, forKey: .totalReps)
        try container.encode(setsCount, forKey: .setsCount)
        try container.encode(sessionLoad, forKey: .sessionLoad)
        try container.encode(trainingDetails, forKey: .trainingDetails)
        try container.encode(comment, forKey: .comment)
    }
}
