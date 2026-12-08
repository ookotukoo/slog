import SwiftUI

struct TemplatesView: View {
    var body: some View {
        EmptyStateView(
            systemImage: "list.bullet.rectangle",
            title: "Пока нет шаблонов",
            subtitle: "Раздел в разработке"
        )
        .navigationTitle("Шаблоны")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    ExercisesView()
                } label: {
                    Image(systemName: "dumbbell")
                        .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                }
                .accessibilityLabel("Упражнения")
            }
        }
    }
}

#Preview {
    NavigationStack { TemplatesView() }
}
