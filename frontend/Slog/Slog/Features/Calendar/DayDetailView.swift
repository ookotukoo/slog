import SwiftUI

struct DayDetailView: View {
    let date: Date

    var body: some View {
        EmptyStateView(
            systemImage: "calendar.day.timeline.left",
            title: "Тренировки за \(date.formatted(date: .long, time: .omitted))",
            subtitle: "Раздел в разработке"
        )
        .navigationTitle(date.formatted(.dateTime.day().month(.wide)))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { DayDetailView(date: .now) }
}
