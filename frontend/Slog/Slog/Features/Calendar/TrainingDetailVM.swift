import Foundation
import Observation

/// Экран сохранённой тренировки: просмотр, редактирование (PUT) и удаление.
/// Список дня и удаление — в `DayDetailVM`, чтобы изменения сразу отражались в DayDetail.
@Observable
@MainActor
final class TrainingDetailVM {
    enum Mode: Equatable {
        case view
        case edit
    }

    let trainingID: Int
    let day: DayDetailVM
    private(set) var mode: Mode = .view
    /// Форма редактирования; есть только в режиме `.edit`.
    private(set) var editor: ActiveTrainingVM?
    var isDiscardAlertPresented = false
    var isDeleteAlertPresented = false

    @ObservationIgnored private let service: any TrainingService
    @ObservationIgnored private let feedback: TrainingFeedback
    @ObservationIgnored private let warning: @MainActor () -> Void
    /// Ответ PUT: показываем его, а не список дня, пока тот не обновился.
    private var updatedTraining: Training?

    init(
        trainingID: Int,
        day: DayDetailVM,
        service: any TrainingService,
        feedback: TrainingFeedback = .live,
        warning: @escaping @MainActor () -> Void = { HapticEngine.warning() }
    ) {
        self.trainingID = trainingID
        self.day = day
        self.service = service
        self.feedback = feedback
        self.warning = warning
    }

    var training: Training? {
        updatedTraining ?? day.training(id: trainingID)
    }

    var isEditing: Bool { mode == .edit }

    /// Пустой комментарий не показываем.
    var comment: String? {
        guard let comment = training?.comment.trimmingCharacters(in: .whitespacesAndNewlines), !comment.isEmpty else {
            return nil
        }
        return comment
    }

    var canSave: Bool { editor?.canSave ?? false }

    var isSaving: Bool { editor?.isSaving ?? false }

    func exerciseName(for id: Int) -> String {
        day.exerciseName(for: id)
    }

    // MARK: - Редактирование

    func startEditing() {
        guard let training, mode == .view else { return }
        editor = ActiveTrainingVM(
            editing: training,
            exerciseName: day.exerciseName(for:),
            service: service,
            feedback: feedback
        )
        mode = .edit
    }

    /// «Вернуться назад»: без изменений — сразу просмотр, иначе спрашиваем.
    func requestExitEditing() {
        guard let editor else { return }
        if editor.hasChanges {
            isDiscardAlertPresented = true
        } else {
            discardChanges()
        }
    }

    /// «Выйти без сохранения»: форма выбрасывается, экран остаётся открытым в режиме просмотра.
    func discardChanges() {
        editor = nil
        mode = .view
    }

    /// Ошибка остаётся в `editor.saveError` — режим и данные формы не меняются.
    func save() async {
        guard let editor else { return }
        await editor.saveDraft()
        guard let saved = editor.savedTraining else { return }
        updatedTraining = saved
        self.editor = nil
        mode = .view
        await day.refresh()
    }

    // MARK: - Удаление

    func requestDelete() {
        isDeleteAlertPresented = true
    }

    /// Успех закрывает экран: `DayDetailVM.delete` сбрасывает `selectedTrainingID`.
    func confirmDelete() async {
        guard let training else { return }
        guard await day.delete(training: training) else { return }
        warning()
        await day.refresh()
    }
}
