import SwiftUI

struct TrafficLightView: View {
    var body: some View {
        EmptyStateView(
            systemImage: "light.beacon.max",
            title: "Светофор нагрузки",
            subtitle: "Раздел в разработке"
        )
        .navigationTitle("Светофор нагрузки")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { TrafficLightView() }
}
