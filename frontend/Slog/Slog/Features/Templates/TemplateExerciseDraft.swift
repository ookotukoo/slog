import Foundation

/// Упражнение шаблона в форме. `TemplateExercise` неизменяемый и без id подходов,
/// а списку SwiftUI нужна стабильная идентичность строк при удалении.
struct TemplateExerciseDraft: Equatable, Identifiable {
    /// Упражнение так, как его увидит сервер, но с ещё не заполненными полями — для сравнения «есть изменения».
    struct Value: Equatable {
        let exerciseId: Int
        let sets: [TemplateSetDraft.Value]
    }

    let exerciseId: Int
    var sets: [TemplateSetDraft]

    var id: Int { exerciseId }

    init(exerciseId: Int, sets: [TemplateSetDraft]) {
        self.exerciseId = exerciseId
        self.sets = sets
    }

    init(_ exercise: TemplateExercise) {
        exerciseId = exercise.exerciseId
        sets = exercise.sets
            .sorted { $0.approachNumber < $1.approachNumber }
            .map(TemplateSetDraft.init)
    }

    var value: Value {
        Value(exerciseId: exerciseId, sets: sets.map(\.value))
    }

    /// `nil`, пока не у всех подходов заполнены повторения и отдых.
    /// Номера подходов — по порядку в форме, с 1: после удаления подхода дыр не остаётся.
    var templateExercise: TemplateExercise? {
        var result: [ExerciseSet] = []
        for (index, set) in sets.enumerated() {
            guard let exerciseSet = set.exerciseSet(approachNumber: index + 1) else { return nil }
            result.append(exerciseSet)
        }
        return TemplateExercise(exerciseId: exerciseId, sets: result)
    }
}

/// Плановый подход в форме. Новый подход пустой: дефолты пришлось бы стирать перед вводом.
struct TemplateSetDraft: Equatable, Identifiable {
    /// Пустой вес уходит на сервер как 0, поэтому `nil` и `0` здесь не различаются.
    struct Value: Equatable {
        let weight: Double
        let repetitions: Int?
        let rest: Int?
    }

    let id: UUID
    var weight: Double?
    var repetitions: Int?
    var rest: Int?

    init(id: UUID = UUID(), weight: Double?, repetitions: Int?, rest: Int?) {
        self.id = id
        self.weight = weight
        self.repetitions = repetitions
        self.rest = rest
    }

    init(_ set: ExerciseSet) {
        self.init(weight: set.weight, repetitions: set.repetitions, rest: set.rest)
    }

    static func makeEmpty() -> TemplateSetDraft {
        TemplateSetDraft(weight: nil, repetitions: nil, rest: nil)
    }

    /// Копия значений с новым id — для «+ подход».
    func copy() -> TemplateSetDraft {
        TemplateSetDraft(weight: weight, repetitions: repetitions, rest: rest)
    }

    var value: Value {
        Value(weight: weight ?? 0, repetitions: repetitions, rest: rest)
    }

    var isMissingRequired: Bool { repetitions == nil || rest == nil }

    func exerciseSet(approachNumber: Int) -> ExerciseSet? {
        guard let repetitions, let rest else { return nil }
        return ExerciseSet(
            approachNumber: approachNumber,
            weight: TemplateNumberFormat.roundedWeight(weight ?? 0),
            repetitions: repetitions,
            rest: rest
        )
    }
}
