import Foundation

/// Упражнение в текущей сессии. `id` — id упражнения из справочника: одно упражнение — одна карточка.
struct SessionExercise: Identifiable, Equatable {
    let id: Int
    let name: String
    var sets: [SessionSet]

    var countedSets: [SessionSet] { sets.filter(\.isCounted) }
}
