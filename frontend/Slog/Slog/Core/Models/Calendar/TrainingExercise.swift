import Foundation

/// `ExerciseTemplateSchemaForCalendar` — элемент `training_details`.
/// Поля `*Exercise` расчётные: их заполняет бэкенд, в запросе они необязательны
/// (nil — ключ не отправляется).
nonisolated struct TrainingExercise: Codable, Sendable, Equatable {
    let exerciseId: Int
    let sets: [ExerciseSet]
    var totalWeightExercise: Double?
    var maxWeightExercise: Double?
    var totalRepsExercise: Int?
    var setsCountExercise: Int?

    init(
        exerciseId: Int,
        sets: [ExerciseSet],
        totalWeightExercise: Double? = nil,
        maxWeightExercise: Double? = nil,
        totalRepsExercise: Int? = nil,
        setsCountExercise: Int? = nil
    ) {
        self.exerciseId = exerciseId
        self.sets = sets
        self.totalWeightExercise = totalWeightExercise
        self.maxWeightExercise = maxWeightExercise
        self.totalRepsExercise = totalRepsExercise
        self.setsCountExercise = setsCountExercise
    }
}
