import SwiftUI

/// Весь путь создания тренировки на дату: системный алерт «Свободная / Из шаблона»
/// → (пикер шаблона) → экран тренировки push-ем в текущий `NavigationStack`.
struct TrainingCreateChoiceSheet: ViewModifier {
    @Bindable var flow: TrainingCreateFlow
    let apiClient: APIClient
    let onSaved: (Training) -> Void

    func body(content: Content) -> some View {
        content
            .alert("Новая тренировка", isPresented: $flow.isChoicePresented, presenting: flow.trainingDate) { _ in
                Button("Свободная тренировка") {
                    flow.choose(.free, service: LiveTrainingService(client: apiClient))
                }
                // Без шаблонов не блокируем: пикер покажет «Нет шаблонов».
                Button("Из шаблона") {
                    flow.choose(.template, service: LiveTrainingService(client: apiClient))
                }
                Button("Отмена", role: .cancel) {
                    flow.cancelChoice()
                }
            } message: { date in
                Text("Выберите тип тренировки на \(DayTitleFormatter.dayMonth(from: date))")
            }
            .sheet(isPresented: $flow.isTemplatePickerPresented, onDismiss: flow.templatePickerDidDismiss) {
                TemplatePickerView(apiClient: apiClient) { template, exerciseName in
                    flow.pickTemplate(template, exerciseName: exerciseName, service: LiveTrainingService(client: apiClient))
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
                        onDiscard: { flow.finish() }
                    )
                }
            }
    }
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
