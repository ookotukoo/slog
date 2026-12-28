import SwiftUI

/// Точка входа экрана: достаёт общий `APIClient` из окружения и создаёт VM.
struct HeatmapView: View {
    @Environment(\.apiClient) private var apiClient
    @State private var vm: HeatmapVM?

    var body: some View {
        Group {
            if let vm {
                HeatmapContentView(vm: vm)
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: String(localized: "heatmap.no_client.title"),
                    subtitle: String(localized: "heatmap.no_client.subtitle")
                )
            } else {
                SkeletonListView()
            }
        }
        .navigationTitle("heatmap.title")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard vm == nil, let apiClient else { return }
            let newVM = HeatmapVM(service: LiveHeatmapService(client: apiClient))
            vm = newVM
            await newVM.load()
        }
    }
}

private struct HeatmapContentView: View {
    @Bindable var vm: HeatmapVM

    // 110 pt: на SE влезают 2 колонки, на 13 Pro и Pro Max — 3; с ростом шрифта колонок становится меньше.
    @ScaledMetric(relativeTo: .body) private var minCardWidth: CGFloat = 110

    var body: some View {
        switch vm.state {
        case .idle, .loading:
            SkeletonListView()
        case .error(let error):
            ErrorView(error: error) { Task { await vm.retry() } }
        case .empty:
            ScrollView {
                VStack(spacing: Theme.Spacing.m) {
                    BodyMapView(summary: .empty)
                    VStack(spacing: Theme.Spacing.xs) {
                        Text(String(localized: "heatmap.empty.title"))
                            .font(Theme.Font.title)
                            .foregroundStyle(Theme.Palette.primary)
                        Text(String(localized: "heatmap.empty.subtitle"))
                            .font(Theme.Font.body)
                            .foregroundStyle(Theme.Palette.secondary)
                    }
                    .multilineTextAlignment(.center)
                }
                .padding(Theme.Spacing.m)
            }
            .refreshable { await vm.refresh() }
        case .loaded(let groups):
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    Text("heatmap.period")
                        .font(Theme.Font.body)
                        .foregroundStyle(Theme.Palette.secondary)
                    BodyMapView(summary: BodyMapSummary(groups: groups))
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: minCardWidth), spacing: Theme.Spacing.s)],
                        spacing: Theme.Spacing.s
                    ) {
                        ForEach(groups) { group in
                            HeatmapCard(group: group)
                        }
                    }
                }
                .padding(Theme.Spacing.m)
            }
            .refreshable { await vm.refresh() }
        }
    }
}

#Preview {
    NavigationStack { HeatmapView() }
}
