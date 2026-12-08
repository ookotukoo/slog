import SwiftUI

struct HeatmapView: View {
    var body: some View {
        EmptyStateView(
            systemImage: "figure.arms.open",
            title: "Нагрузка по мышцам",
            subtitle: "Раздел в разработке"
        )
        .navigationTitle("Нагрузка по мышцам")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { HeatmapView() }
}
