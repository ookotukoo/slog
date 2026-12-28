import SwiftUI

struct AnalyticsHomeView: View {
    var body: some View {
        List {
            NavigationLink {
                AnalyticsChartsView()
            } label: {
                Label("analytics.home.charts", systemImage: "chart.xyaxis.line")
            }
            NavigationLink {
                HeatmapView()
            } label: {
                Label("analytics.home.heatmap", systemImage: "figure.arms.open")
            }
            NavigationLink {
                TrafficLightView()
            } label: {
                Label("analytics.home.traffic_light", systemImage: "light.beacon.max")
            }
        }
        .navigationTitle("analytics.home.title")
    }
}

#Preview {
    NavigationStack { AnalyticsHomeView() }
}
