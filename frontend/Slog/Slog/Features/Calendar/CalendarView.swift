import SwiftUI

struct CalendarView: View {
    var body: some View {
        EmptyStateView(
            systemImage: "calendar",
            title: "Здесь будет история тренировок",
            subtitle: "Раздел в разработке"
        )
        .navigationTitle("Календарь")
    }
}

#Preview {
    NavigationStack { CalendarView() }
}
