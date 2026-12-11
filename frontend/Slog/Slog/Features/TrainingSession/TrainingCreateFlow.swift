import Foundation
import Observation

/// Создание тренировки на выбранную дату вне таба «Тренировка» (DayDetail, календарь):
/// выбор «Свободная / Из шаблона» → (пикер шаблона) → экран тренировки.
/// Сессия живёт, пока открыт её экран: уход без сохранения = отказ от неё.
@Observable
@MainActor
final class TrainingCreateFlow {
    enum Choice: Equatable {
        case free
        case template
    }

    private(set) var trainingDate: Date?
    /// Системный алерт сам сбрасывает флаг при любой кнопке.
    var isChoicePresented = false
    var isTemplatePickerPresented = false
    private(set) var session: ActiveTrainingVM?

    @ObservationIgnored private let feedback: TrainingFeedback
    @ObservationIgnored private let now: () -> Date
    /// Сессия из шаблона ждёт закрытия шита: push во время анимации закрытия SwiftUI может проигнорировать.
    @ObservationIgnored private var pendingSession: ActiveTrainingVM?

    init(feedback: TrainingFeedback = .live, now: @escaping () -> Date = Date.init) {
        self.feedback = feedback
        self.now = now
    }

    var isSessionPresented: Bool {
        get { session != nil }
        set { if !newValue { session = nil } }
    }

    func begin(date: Date) {
        guard session == nil, !isChoicePresented else { return }
        trainingDate = date
        isChoicePresented = true
    }

    // MARK: - Алерт выбора

    func choose(_ choice: Choice, service: any TrainingService) {
        guard let trainingDate else { return }
        isChoicePresented = false
        switch choice {
        case .free:
            session = ActiveTrainingVM(trainingDate: trainingDate, service: service, feedback: feedback, now: now)
        case .template:
            isTemplatePickerPresented = true
        }
    }

    /// «Отмена»: закрыть без выбора.
    func cancelChoice() {
        isChoicePresented = false
    }

    // MARK: - Пикер шаблона

    func pickTemplate(_ template: TrainingTemplate, exerciseName: (Int) -> String, service: any TrainingService) {
        guard let trainingDate else { return }
        pendingSession = ActiveTrainingVM(
            trainingDate: trainingDate,
            template: template,
            exerciseName: exerciseName,
            service: service,
            feedback: feedback,
            now: now
        )
        isTemplatePickerPresented = false
    }

    func templatePickerDidDismiss() {
        guard let pendingSession else { return }
        session = pendingSession
        self.pendingSession = nil
    }

    /// Сохранено или отменено — экран тренировки закрывается.
    func finish() {
        session = nil
    }
}
