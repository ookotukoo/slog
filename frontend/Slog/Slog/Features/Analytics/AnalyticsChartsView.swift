import SwiftUI

struct AnalyticsChartsView: View {
    var body: some View {
        EmptyStateView(
            systemImage: "chart.xyaxis.line",
            title: "Графики прогресса",
            subtitle: "Раздел в разработке"
        )
        .navigationTitle("Графики прогресса")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { AnalyticsChartsView() }
}
