import SwiftUI

struct TrainingHomeView: View {
    var body: some View {
        EmptyStateView(
            systemImage: "figure.strengthtraining.traditional",
            title: "Начните тренировку",
            subtitle: "Раздел в разработке",
            actions: [
                .init(title: "Свободная тренировка", isEnabled: false) {},
                .init(title: "Из шаблона", isEnabled: false) {}
            ]
        )
        .navigationTitle("Тренировка")
    }
}

#Preview {
    NavigationStack { TrainingHomeView() }
}
