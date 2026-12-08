import SwiftUI

struct AnalyticsHomeView: View {
    var body: some View {
        List {
            NavigationLink {
                AnalyticsChartsView()
            } label: {
                Label("Графики прогресса", systemImage: "chart.xyaxis.line")
            }
            NavigationLink {
                HeatmapView()
            } label: {
                Label("Нагрузка по мышцам", systemImage: "figure.arms.open")
            }
            NavigationLink {
                TrafficLightView()
            } label: {
                Label("Светофор нагрузки", systemImage: "light.beacon.max")
            }
        }
        .navigationTitle("Аналитика")
    }
}

#Preview {
    NavigationStack { AnalyticsHomeView() }
}
