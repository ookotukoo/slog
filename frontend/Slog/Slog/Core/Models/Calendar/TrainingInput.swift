import Foundation

/// `CalendarInSchema` — тело `POST /calendar/{date}/`.
/// Расчётные поля необязательны: бэкенд всё равно пересчитывает их сам (nil — ключ не отправляется).
nonisolated struct TrainingInput: Codable, Sendable, Equatable {
    /// 1…10; по схеме необязателен, но без него сервер отвечает 500.
    let sRPE: Int
    /// Длительность в секундах; фактически ≥ 60.
    let time: Int
    var totalWeight: Double?
    var maxWeight: Double?
    var totalReps: Int?
    var setsCount: Int?
    let trainingDetails: [TrainingExercise]
    /// Обязателен, может быть пустой строкой.
    let comment: String

    init(
        sRPE: Int,
        time: Int,
        totalWeight: Double? = nil,
        maxWeight: Double? = nil,
        totalReps: Int? = nil,
        setsCount: Int? = nil,
        trainingDetails: [TrainingExercise],
        comment: String
    ) {
        self.sRPE = sRPE
        self.time = time
        self.totalWeight = totalWeight
        self.maxWeight = maxWeight
        self.totalReps = totalReps
        self.setsCount = setsCount
        self.trainingDetails = trainingDetails
        self.comment = comment
    }
}
