import Foundation
import Observation

/// Состояние формы создания/редактирования. Сохранение делегирует `ExercisesVM`, чтобы список обновился сразу.
@Observable
@MainActor
final class ExerciseFormVM {
    enum Mode: Equatable {
        case create
        case edit(Exercise)
    }

    /// Ограничения `ExercisesInSchema` (контракт п. 4.3).
    static let nameMaxLength = 70
    static let defaultCoefficient = 1.0
    static let coefficientError = String(localized: "exercises.form.error.coefficient")

    /// `MuscleGroupCoefSchema.coefficient`: `0 < k ≤ 1` (контракт п. 4.2).
    static func isValidCoefficient(_ value: Double) -> Bool {
        value > 0 && value <= 1
    }

    let mode: Mode
    var name: String
    var typeId: Int?
    /// Выбранные группы: id → введённый коэффициент (текст из поля ввода).
    private(set) var coefficientTexts: [Int: String]

    private(set) var nameError: String?
    private(set) var typeError: String?
    private(set) var groupsError: String?
    private(set) var coefficientErrors: [Int: String] = [:]
    var saveError: AppError?
    private(set) var isSaving = false

    @ObservationIgnored private let parent: ExercisesVM
    @ObservationIgnored private let locale: Locale
    /// Группы, сохранённые в упражнении: имя денормализовано и может отсутствовать в справочнике.
    @ObservationIgnored private let storedGroups: [MuscleGroupCoefficient]
    /// Форма в момент открытия — для «есть ли изменения».
    @ObservationIgnored private var initialSnapshot: Snapshot?

    private struct Snapshot: Equatable {
        let name: String
        let typeId: Int?
        let coefficients: [Int: Double?]
    }

    init(mode: Mode, parent: ExercisesVM, locale: Locale = AppLocale.current) {
        self.mode = mode
        self.parent = parent
        self.locale = locale
        switch mode {
        case .create:
            name = ""
            typeId = nil
            coefficientTexts = [:]
            storedGroups = []
        case .edit(let exercise):
            name = exercise.name
            typeId = exercise.typeOfExerciseId
            storedGroups = exercise.muscleGroupInExercise
            coefficientTexts = Dictionary(
                exercise.muscleGroupInExercise.map { ($0.id, CoefficientFormat.string($0.coefficient, locale: locale)) }
            ) { first, _ in first }
        }
        initialSnapshot = snapshot
    }

    /// Сравнение по значению: «0,5» и «0.5» — одно и то же.
    var hasChanges: Bool { snapshot != initialSnapshot }

    private var snapshot: Snapshot {
        Snapshot(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            typeId: typeId,
            coefficients: coefficientTexts.mapValues { CoefficientFormat.parse($0, locale: locale) }
        )
    }

    var title: String {
        mode == .create ? String(localized: "exercises.form.title.create") : String(localized: "exercises.form.title.edit")
    }

    var exerciseTypes: [ExerciseType] { parent.exerciseTypes }
    var catalogError: AppError? { parent.catalogError }
    var isCatalogLoading: Bool { parent.isCatalogLoading }

    func loadCatalog() async {
        await parent.loadCatalogIfNeeded()
    }

    /// Справочник групп + сохранённые в упражнении, которых в справочнике уже нет.
    var muscleGroups: [MuscleGroup] {
        let catalog = parent.muscleGroups
        let known = Set(catalog.map(\.id))
        let missing = storedGroups.filter { !known.contains($0.id) }.map { MuscleGroup(id: $0.id, name: $0.name) }
        return catalog + missing
    }

    func isSelected(_ group: MuscleGroup) -> Bool {
        coefficientTexts[group.id] != nil
    }

    func toggle(_ group: MuscleGroup) {
        if coefficientTexts[group.id] == nil {
            coefficientTexts[group.id] = CoefficientFormat.string(Self.defaultCoefficient, locale: locale)
        } else {
            coefficientTexts[group.id] = nil
            coefficientErrors[group.id] = nil
        }
        groupsError = nil
    }

    func setCoefficientText(_ text: String, for group: MuscleGroup) {
        guard coefficientTexts[group.id] != nil else { return }
        coefficientTexts[group.id] = text
        coefficientErrors[group.id] = nil
    }

    /// `nil` — есть ошибки, они показаны инлайн.
    func validatedInput() -> ExerciseInput? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty {
            nameError = String(localized: "exercises.form.error.name_empty")
        } else if trimmedName.count > Self.nameMaxLength {
            nameError = String(localized: "exercises.form.error.name_too_long", defaultValue: "\(Self.nameMaxLength)")
        } else {
            nameError = nil
        }

        typeError = typeId == nil ? String(localized: "exercises.form.error.type_missing") : nil
        // Пустой массив контракт допускает, но такое упражнение не попадёт в тепловую карту.
        groupsError = coefficientTexts.isEmpty ? String(localized: "exercises.form.error.groups_missing") : nil

        var groups: [MuscleGroupCoefficient] = []
        var errors: [Int: String] = [:]
        for group in muscleGroups {
            guard let text = coefficientTexts[group.id] else { continue }
            if let value = CoefficientFormat.parse(text, locale: locale), Self.isValidCoefficient(value) {
                groups.append(MuscleGroupCoefficient(id: group.id, name: group.name, coefficient: value))
            } else {
                errors[group.id] = Self.coefficientError
            }
        }
        coefficientErrors = errors

        guard nameError == nil, typeError == nil, groupsError == nil, errors.isEmpty, let typeId else {
            return nil
        }
        return ExerciseInput(name: trimmedName, typeOfExerciseId: typeId, muscleGroupInExercise: groups)
    }

    /// `true` — сохранено, форму можно закрыть.
    func save() async -> Bool {
        guard !isSaving, let input = validatedInput() else { return false }
        isSaving = true
        defer { isSaving = false }
        let error: AppError?
        switch mode {
        case .create:
            error = await parent.create(input)
        case .edit(let original):
            error = await parent.update(original, with: input)
        }
        saveError = error
        return error == nil
    }
}
