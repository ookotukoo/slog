import Foundation
import Observation

/// Экран упражнения: просмотр, редактирование и удаление (паттерн `TrainingDetailVM`).
/// Данные и запросы — в `ExercisesVM`, чтобы изменения сразу попадали в список.
@Observable
@MainActor
final class ExerciseDetailVM {
    let exerciseID: Int
    let list: ExercisesVM
    /// Форма редактирования; есть только в режиме редактирования.
    private(set) var editor: ExerciseFormVM?
    var isDiscardAlertPresented = false
    var isDeleteAlertPresented = false

    @ObservationIgnored private let feedback: Feedback

    /// Haptics через замыкания, чтобы тесты не дёргали UIKit.
    struct Feedback {
        let saved: @MainActor () -> Void
        let saveFailed: @MainActor () -> Void
        let deleted: @MainActor () -> Void

        static let live = Feedback(
            saved: { HapticEngine.success() },
            saveFailed: { HapticEngine.error() },
            deleted: { HapticEngine.warning() }
        )
    }

    init(exerciseID: Int, list: ExercisesVM, feedback: Feedback = .live) {
        self.exerciseID = exerciseID
        self.list = list
        self.feedback = feedback
    }

    var exercise: Exercise? { list.exercise(id: exerciseID) }

    var isEditing: Bool { editor != nil }

    /// Системные упражнения — только просмотр.
    var canEdit: Bool { exercise.map { !$0.isGlobal } ?? false }

    // MARK: - Редактирование

    func startEditing() {
        guard canEdit, editor == nil, let exercise else { return }
        editor = ExerciseFormVM(mode: .edit(exercise), parent: list)
    }

    /// Стрелка назад: без изменений — сразу просмотр, иначе спрашиваем.
    func requestExitEditing() {
        guard let editor else { return }
        if editor.hasChanges {
            isDiscardAlertPresented = true
        } else {
            discardChanges()
        }
    }

    func discardChanges() {
        editor = nil
    }

    /// Успех возвращает в просмотр с данными из ответа сервера; при ошибке форма остаётся.
    func save() async {
        guard let editor, !editor.isSaving else { return }
        guard await editor.save() else {
            feedback.saveFailed()
            return
        }
        self.editor = nil
        feedback.saved()
    }

    // MARK: - Удаление

    func requestDelete() {
        isDeleteAlertPresented = true
    }

    /// Успех закрывает экран: `ExercisesVM.delete` сбрасывает `selectedExerciseID` и тихо обновляет список.
    func confirmDelete() async {
        guard let exercise, await list.delete(exercise) else { return }
        feedback.deleted()
    }
}
