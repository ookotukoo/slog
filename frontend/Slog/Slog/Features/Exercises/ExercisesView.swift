import SwiftUI

struct ExercisesView: View {
    var body: some View {
        EmptyStateView(
            systemImage: "dumbbell",
            title: "Справочник упражнений",
            subtitle: "Раздел в разработке"
        )
        .navigationTitle("Упражнения")
    }
}

#Preview {
    NavigationStack { ExercisesView() }
}
