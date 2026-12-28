import Foundation

/// Регион на схеме тела — одна группа мышц.
enum BodyRegionId: CaseIterable, Sendable {
    case quadriceps
    case hamstrings
    case glutes
    case adductors
    case calves
    case lowerBack
    case lats
    case traps
    case rhomboids
    case chest
    case frontDelts
    case sideDelts
    case rearDelts
    case biceps
    case triceps
    case abs
    case obliques
    case forearms

    /// id групп мышц из БД. Ручки со справочником регионов нет — соответствие зашито на клиенте.
    static let byMuscleGroupId: [Int: BodyRegionId] = [
        1: .quadriceps,
        2: .hamstrings,
        3: .glutes,
        4: .adductors,
        5: .calves,
        6: .lowerBack,
        7: .lats,
        8: .traps,
        9: .rhomboids,
        10: .chest,
        11: .frontDelts,
        12: .sideDelts,
        13: .rearDelts,
        14: .biceps,
        15: .triceps,
        16: .abs,
        17: .obliques,
        18: .forearms
    ]

    init?(muscleGroupId: Int) {
        guard let region = Self.byMuscleGroupId[muscleGroupId] else { return nil }
        self = region
    }
}
