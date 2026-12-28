import Foundation
import Observation

/// Создание и редактирование шаблона. Экрана просмотра нет: тап по шаблону сразу открывает эту форму.
@Observable
@MainActor
final class TemplateEditVM {
    enum Mode: Equatable, Hashable {
        case create
        case edit(templateId: Int)
    }

    /// Сохранённая версия формы: с ней сравнивается текущая и к ней возвращается «Выйти без сохранения».
    struct Snapshot: Equatable {
        let name: String
        let exercises: [TemplateExerciseDraft]
    }

    enum ValidationIssue: Equatable, CaseIterable {
        case emptyName
        case nameTooLong
        case noExercises
        case exerciseWithoutSets
        case missingRequiredFields
        case invalidRepetitions
        case invalidRest
        case invalidWeight

        var message: String {
            switch self {
            case .emptyName: return String(localized: "templates.edit.error.empty_name")
            case .nameTooLong: return String(localized: "templates.edit.error.name_too_long", defaultValue: "\(TemplateEditVM.maxNameLength)")
            case .noExercises: return String(localized: "templates.edit.error.no_exercises")
            case .exerciseWithoutSets: return String(localized: "templates.edit.error.exercise_without_sets")
            case .missingRequiredFields: return String(localized: "templates.edit.error.missing_required_fields")
            case .invalidRepetitions: return String(localized: "templates.edit.error.invalid_repetitions")
            case .invalidRest: return String(localized: "templates.edit.error.invalid_rest")
            case .invalidWeight: return String(localized: "templates.edit.error.invalid_weight")
            }
        }
    }

    /// `TrainingTemplateInSchema.name` — не длиннее 50 (контракт п. 4.4).
    nonisolated static let maxNameLength = 50

    let mode: Mode
    /// `.empty` — шаблон не найден (удалён в другом месте).
    private(set) var state: ViewState<Snapshot>
    var name = ""
    private(set) var exercises: [TemplateExerciseDraft] = []
    private(set) var isSaving = false
    private(set) var isDeleting = false
    /// Экран закончил работу (сохранение, удаление, выход) — View закрывает его.
    private(set) var isFinished = false
    var saveError: AppError?
    var deleteError: AppError?
    var isDiscardAlertPresented = false
    var isDeleteAlertPresented = false

    @ObservationIgnored private let service: any TemplatesService
    @ObservationIgnored private let exercisesService: any ExercisesService
    @ObservationIgnored private let onChange: @MainActor () async -> Void
    @ObservationIgnored private let success: @MainActor () -> Void
    @ObservationIgnored private let warning: @MainActor () -> Void
    private var exerciseNames: [Int: String] = [:]

    init(
        mode: Mode,
        service: any TemplatesService,
        exercisesService: any ExercisesService,
        onChange: @escaping @MainActor () async -> Void = {},
        success: @escaping @MainActor () -> Void = { HapticEngine.success() },
        warning: @escaping @MainActor () -> Void = { HapticEngine.warning() }
    ) {
        self.mode = mode
        self.service = service
        self.exercisesService = exercisesService
        self.onChange = onChange
        self.success = success
        self.warning = warning
        switch mode {
        case .create: state = .loaded(Snapshot(name: "", exercises: []))
        case .edit: state = .idle
        }
    }

    var isEditMode: Bool {
        if case .edit = mode { return true }
        return false
    }

    var title: String { isEditMode ? String(localized: "templates.edit.title") : String(localized: "templates.edit.title_new") }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// То, что уйдёт на сервер; `nil`, пока есть подход без повторений или отдыха.
    var input: TrainingTemplateInput? {
        var details: [TemplateExercise] = []
        for exercise in exercises {
            guard let templateExercise = exercise.templateExercise else { return nil }
            details.append(templateExercise)
        }
        return TrainingTemplateInput(name: trimmedName, details: details)
    }

    /// Сравнение по значению: пробелы по краям имени и «пустой вес ↔ 0» изменениями не считаются.
    var hasChanges: Bool {
        guard case .loaded(let original) = state else { return false }
        return trimmedName != original.name || exercises.map(\.value) != original.exercises.map(\.value)
    }

    var validationIssues: [ValidationIssue] {
        let sets = exercises.flatMap(\.sets)
        var issues: [ValidationIssue] = []
        if trimmedName.isEmpty { issues.append(.emptyName) }
        if trimmedName.count > Self.maxNameLength { issues.append(.nameTooLong) }
        if exercises.isEmpty { issues.append(.noExercises) }
        if exercises.contains(where: { $0.sets.isEmpty }) { issues.append(.exerciseWithoutSets) }
        // Пустой вес допустим (уйдёт 0), пустые повторения и отдых — нет.
        if sets.contains(where: \.isMissingRequired) { issues.append(.missingRequiredFields) }
        if sets.contains(where: { ($0.repetitions ?? 1) < 1 }) { issues.append(.invalidRepetitions) }
        if sets.contains(where: { ($0.rest ?? 1) < 1 }) { issues.append(.invalidRest) }
        if sets.contains(where: { ($0.weight ?? 0) < 0 }) { issues.append(.invalidWeight) }
        return issues
    }

    var isValid: Bool { validationIssues.isEmpty }

    var isBusy: Bool { isSaving || isDeleting }

    var canSave: Bool {
        guard case .loaded = state else { return false }
        return isValid && !isBusy
    }

    func exerciseName(for id: Int) -> String {
        exerciseNames[id] ?? String(localized: "templates.edit.exercise_fallback", defaultValue: "\(id)")
    }

    func containsExercise(id: Int) -> Bool {
        exercises.contains { $0.exerciseId == id }
    }

    func canRemoveSet(exerciseId: Int) -> Bool {
        (exercises.first { $0.exerciseId == exerciseId }?.sets.count ?? 0) > 1
    }

    var canRemoveExercise: Bool { exercises.count > 1 }

    // MARK: - Загрузка

    /// Ручки `GET /trainingtemplate/{id}/` нет — берём шаблон из `all()` по id.
    func load() async {
        async let names: Void = loadExerciseNamesIfNeeded()
        if case .edit(let templateId) = mode {
            state = .loading
            do {
                if let template = try await service.all().first(where: { $0.id == templateId }) {
                    fill(from: template)
                } else {
                    state = .empty
                }
            } catch is CancellationError {
            } catch {
                state = .error(error as? AppError ?? .unknown)
            }
        }
        await names
    }

    // MARK: - Упражнения и подходы

    func addExercise(_ exercise: Exercise) {
        exerciseNames[exercise.id] = exercise.name
        guard !containsExercise(id: exercise.id) else { return }
        exercises.append(TemplateExerciseDraft(exerciseId: exercise.id, sets: [.makeEmpty()]))
    }

    /// Последнее упражнение не удаляется: шаблон без упражнений сервер не сохранит.
    func removeExercise(id: Int) {
        guard canRemoveExercise else { return }
        exercises.removeAll { $0.exerciseId == id }
    }

    /// Новый подход копирует предыдущий вместе с пустыми полями: в зале подходы обычно повторяются.
    func addSet(exerciseId: Int) {
        guard let index = exerciseIndex(exerciseId) else { return }
        let set = exercises[index].sets.last?.copy() ?? .makeEmpty()
        exercises[index].sets.append(set)
    }

    /// `nil` — поле очищено.
    func updateWeight(exerciseId: Int, setId: UUID, _ weight: Double?) {
        updateSet(exerciseId: exerciseId, setId: setId) { $0.weight = weight.map(TemplateNumberFormat.roundedWeight) }
    }

    func updateRepetitions(exerciseId: Int, setId: UUID, _ repetitions: Int?) {
        updateSet(exerciseId: exerciseId, setId: setId) { $0.repetitions = repetitions }
    }

    func updateRest(exerciseId: Int, setId: UUID, _ rest: Int?) {
        updateSet(exerciseId: exerciseId, setId: setId) { $0.rest = rest }
    }

    /// Последний подход упражнения не удаляется — минимум один.
    func removeSet(exerciseId: Int, setId: UUID) {
        guard canRemoveSet(exerciseId: exerciseId), let index = exerciseIndex(exerciseId) else { return }
        exercises[index].sets.removeAll { $0.id == setId }
    }

    // MARK: - Сохранение и удаление

    /// При ошибке форма не трогается — пользователь повторяет из алерта.
    func save() async {
        guard canSave, let body = input else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let saved: TrainingTemplate
            switch mode {
            case .create: saved = try await service.create(body)
            case .edit(let templateId): saved = try await service.update(id: templateId, body)
            }
            fill(from: saved)
        } catch is CancellationError {
            return
        } catch {
            saveError = error as? AppError ?? .unknown
            return
        }
        success()
        await onChange()
        isFinished = true
    }

    func requestDelete() {
        guard isEditMode, !isBusy else { return }
        isDeleteAlertPresented = true
    }

    func delete() async {
        guard case .edit(let templateId) = mode, !isBusy else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await service.delete(id: templateId)
        } catch is CancellationError {
            return
        } catch {
            deleteError = error as? AppError ?? .unknown
            return
        }
        warning()
        await onChange()
        isFinished = true
    }

    // MARK: - Выход

    /// «Назад»: без изменений — сразу в список, иначе спрашиваем.
    func requestExit() {
        if hasChanges {
            isDiscardAlertPresented = true
        } else {
            isFinished = true
        }
    }

    /// «Выйти без сохранения»: форма возвращается к сохранённой версии, экран уходит в список.
    func discardChanges() {
        if case .loaded(let original) = state {
            name = original.name
            exercises = original.exercises
        }
        isFinished = true
    }

    // MARK: - Private

    private func fill(from template: TrainingTemplate) {
        let drafts = template.details.map(TemplateExerciseDraft.init)
        name = template.name
        exercises = drafts
        state = .loaded(Snapshot(name: template.name.trimmingCharacters(in: .whitespacesAndNewlines), exercises: drafts))
    }

    private func exerciseIndex(_ exerciseId: Int) -> Int? {
        exercises.firstIndex { $0.exerciseId == exerciseId }
    }

    private func updateSet(exerciseId: Int, setId: UUID, _ change: (inout TemplateSetDraft) -> Void) {
        guard let index = exerciseIndex(exerciseId),
              let setIndex = exercises[index].sets.firstIndex(where: { $0.id == setId }) else { return }
        change(&exercises[index].sets[setIndex])
    }

    // Названий в шаблоне нет; без справочника строки подпишутся «Упражнение №id».
    private func loadExerciseNamesIfNeeded() async {
        guard exerciseNames.isEmpty, let list = try? await exercisesService.list() else { return }
        for exercise in list where exerciseNames[exercise.id] == nil {
            exerciseNames[exercise.id] = exercise.name
        }
    }
}
