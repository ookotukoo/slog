import Foundation
import Observation

/// Живёт на уровне таба «Тренировка»: держит активную сессию, пока пользователь ходит по приложению.
@Observable
@MainActor
final class TrainingHomeVM {
    enum Screen: Equatable {
        /// А: ни сессии, ни сохранённой тренировки.
        case start
        /// Б: есть незавершённая сессия — только «Открыть текущую тренировку».
        case activeSession
        /// В: тренировка только что сохранена — карточка из ответа сервера.
        case saved(Training)
    }

    private(set) var activeSession: ActiveTrainingVM?
    /// Хранится до ухода с таба; пока идёт новая сессия — не показывается, но и не удаляется.
    private(set) var lastSavedTraining: Training?
    var isSessionPresented = false
    var isTemplatePickerPresented = false

    @ObservationIgnored private let now: () -> Date
    /// `nil` — черновик не ведётся (неизвестен владелец).
    @ObservationIgnored private let draftAutosave: ActiveTrainingVM.DraftAutosave?

    init(
        userId: Int? = nil,
        draftStorage: any DraftStoring = DraftStorage.shared,
        draftDebounce: Duration = ActiveTrainingVM.draftDebounce,
        now: @escaping () -> Date = Date.init
    ) {
        self.now = now
        draftAutosave = userId.map {
            ActiveTrainingVM.DraftAutosave(userId: $0, storage: draftStorage, debounce: draftDebounce)
        }
    }

    var screen: Screen {
        if activeSession != nil { return .activeSession }
        if let lastSavedTraining { return .saved(lastSavedTraining) }
        return .start
    }

    /// Активную сессию не пересоздаём — иначе потеряются записанные подходы.
    func startFreeTraining(service: any TrainingService) {
        if activeSession == nil {
            activeSession = ActiveTrainingVM(
                trainingDate: now(),
                service: service,
                now: now,
                draftAutosave: draftAutosave
            )
        }
        isSessionPresented = true
    }

    func showTemplatePicker() {
        guard activeSession == nil else { return }
        isTemplatePickerPresented = true
    }

    /// Сессия создаётся сразу, а открывается после закрытия шита (`templatePickerDidDismiss`):
    /// push во время анимации закрытия шита SwiftUI может проигнорировать.
    func startTemplateTraining(
        _ template: TrainingTemplate,
        exerciseName: (Int) -> String,
        service: any TrainingService
    ) {
        if activeSession == nil {
            activeSession = ActiveTrainingVM(
                trainingDate: now(),
                template: template,
                exerciseName: exerciseName,
                service: service,
                now: now,
                draftAutosave: draftAutosave
            )
        }
        isTemplatePickerPresented = false
    }

    func templatePickerDidDismiss() {
        if activeSession != nil {
            isSessionPresented = true
        }
    }

    func resumeSession() {
        guard activeSession != nil else { return }
        isSessionPresented = true
    }

    func finishSession(saved training: Training) {
        lastSavedTraining = training
        activeSession = nil
        isSessionPresented = false
    }

    /// Черновик после перезапуска: сессия собирается заново и сразу открывается.
    /// Живую сессию не подменяем — в ней свежее данные, чем на диске.
    func restore(from draft: TrainingDraft, service: any TrainingService) {
        if activeSession == nil {
            let session = ActiveTrainingVM(
                trainingDate: draft.trainingDate,
                service: service,
                now: now,
                draftAutosave: draftAutosave
            )
            session.restore(from: draft)
            activeSession = session
        }
        lastSavedTraining = nil
        isSessionPresented = true
    }

    /// Корзина в навбаре тренировки: сессия удаляется без сохранения, вместе с черновиком.
    func discardSession() {
        activeSession?.deleteDraft()
        activeSession = nil
        isSessionPresented = false
    }

    func resetSavedTraining() {
        lastSavedTraining = nil
    }

    // MARK: - Уход с таба

    // VM принадлежит @State в TrainingHomeView, а смену таба видит только MainTabView.
    // Слабая ссылка не продлевает жизнь VM: после выхода из аккаунта сессия не переживёт MainTabView.
    private static weak var current: TrainingHomeVM?

    func becomeCurrent() {
        Self.current = self
    }

    static func trainingTabDidResign() {
        current?.resetSavedTraining()
    }
}
