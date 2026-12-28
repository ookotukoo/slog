import SwiftUI

/// Весь путь создания тренировки на дату: системный алерт «Свободная / Из шаблона»
/// → (пикер шаблона) → экран тренировки push-ем в текущий `NavigationStack`.
struct TrainingCreateChoiceSheet: ViewModifier {
    @Bindable var flow: TrainingCreateFlow
    let apiClient: APIClient
    let onSaved: (Training) -> Void
    @Environment(\.draftOwnerId) private var draftOwnerId

    private var draftAutosave: ActiveTrainingVM.DraftAutosave? {
        draftOwnerId.map { ActiveTrainingVM.DraftAutosave(userId: $0, storage: DraftStorage.shared) }
    }

    func body(content: Content) -> some View {
        content
            .alert("training.choice.title", isPresented: $flow.isChoicePresented, presenting: flow.trainingDate) { _ in
                Button("training.choice.free") {
                    flow.choose(.free, service: LiveTrainingService(client: apiClient), draftAutosave: draftAutosave)
                }
                // Без шаблонов не блокируем: пикер покажет «Нет шаблонов».
                Button("training.choice.template") {
                    flow.choose(.template, service: LiveTrainingService(client: apiClient))
                }
                Button("training.common.cancel", role: .cancel) {
                    flow.cancelChoice()
                }
            } message: { date in
                Text(String(localized: "training.choice.message", defaultValue: "\(DayTitleFormatter.dayMonth(from: date))"))
            }
            .sheet(isPresented: $flow.isTemplatePickerPresented, onDismiss: flow.templatePickerDidDismiss) {
                TemplatePickerView(apiClient: apiClient) { template, exerciseName in
                    flow.pickTemplate(
                        template,
                        exerciseName: exerciseName,
                        service: LiveTrainingService(client: apiClient),
                        draftAutosave: draftAutosave
                    )
                }
            }
            .navigationDestination(isPresented: $flow.isSessionPresented) {
                if let session = flow.session {
                    ActiveTrainingView(
                        vm: session,
                        exitStyle: .cancel,
                        onSaved: { training in
                            flow.finish()
                            onSaved(training)
                        },
                        onDiscard: { flow.discard() }
                    )
                }
            }
    }
}

/// Владелец черновика для тренировок, созданных вне таба «Тренировка»: календарные экраны
/// про пользователя не знают, его задаёт MainTabView. `nil` — черновик не ведётся.
extension EnvironmentValues {
    @Entry var draftOwnerId: Int?
}

extension View {
    func trainingCreateChoice(
        _ flow: TrainingCreateFlow,
        apiClient: APIClient,
        onSaved: @escaping (Training) -> Void
    ) -> some View {
        modifier(TrainingCreateChoiceSheet(flow: flow, apiClient: apiClient, onSaved: onSaved))
    }
}
