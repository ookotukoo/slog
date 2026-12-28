import SwiftUI

/// Точка входа из календаря: достаёт общий `APIClient` из окружения и создаёт VM.
struct DayDetailView: View {
    let date: Date

    @Environment(\.apiClient) private var apiClient
    @State private var vm: DayDetailVM?

    var body: some View {
        Group {
            if let vm, let apiClient {
                DayDetailContentView(vm: vm, apiClient: apiClient)
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: String(localized: "calendar.load_failed.title"),
                    subtitle: String(localized: "calendar.load_failed.subtitle")
                )
            } else {
                // Тот же skeleton, что и при загрузке VM, — без мигания спиннер → список.
                SkeletonListView(rowCount: 3)
            }
        }
        .navigationTitle(DayTitleFormatter.dayMonth(from: date))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard vm == nil, let apiClient else { return }
            let model = DayDetailVM(date: date, service: LiveDayDetailService(client: apiClient))
            vm = model
            await model.load(for: date)
        }
    }
}

private struct DayDetailContentView: View {
    @Bindable var vm: DayDetailVM
    let apiClient: APIClient

    @State private var createFlow = TrainingCreateFlow()

    var body: some View {
        content
            .navigationDestination(item: $vm.selectedTrainingID) { id in
                TrainingDetailView(day: vm, trainingID: id)
            }
            .trainingCreateChoice(createFlow, apiClient: apiClient) { _ in
                Task { await vm.refresh() }
            }
            .toolbar {
                if showsCreateButton {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: createTraining) {
                            Image(systemName: "plus")
                                .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                        }
                        .accessibilityLabel("calendar.day.create.accessibility")
                    }
                }
            }
            .errorAlert($vm.refreshError, onRetry: { Task { await vm.refresh() } })
    }

    private var showsCreateButton: Bool {
        switch vm.state {
        case .idle, .loading: return false
        case .loaded, .empty, .error: return true
        }
    }

    private func createTraining() {
        createFlow.begin(date: vm.date)
    }

    @ViewBuilder
    private var content: some View {
        switch vm.state {
        case .idle, .loading:
            SkeletonListView(rowCount: 3)
        case .error(let error):
            ErrorView(error: error) { Task { await vm.retry() } }
                .refreshable { await vm.refresh() }
        case .empty:
            EmptyStateView(
                systemImage: "calendar.badge.plus",
                title: String(localized: "calendar.day.empty.title"),
                subtitle: vm.title,
                action: .init(title: String(localized: "calendar.day.empty.create_button"), handler: createTraining)
            )
            .refreshable { await vm.refresh() }
        case .loaded(let trainings):
            List {
                Section {
                    ForEach(trainings) { training in
                        Button {
                            vm.selectedTrainingID = training.id
                        } label: {
                            TrainingCard(training: training)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("calendar.day.training.accessibility_hint")
                    }
                } header: {
                    Text(vm.title)
                        .font(Theme.Font.headline)
                        .foregroundStyle(Theme.Palette.primary)
                        .textCase(nil)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await vm.refresh() }
        }
    }
}

private struct TrainingCard: View {
    let training: Training

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Label(TrainingFormat.duration(seconds: training.time), systemImage: "clock")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.secondary)
                    .accessibilityLabel(String(localized: "calendar.day.training.duration_accessibility", defaultValue: "\(TrainingFormat.duration(seconds: training.time))"))
                TrainingMetricsView(training: training)
            }
            Image(systemName: "chevron.right")
                .font(Theme.Font.caption.weight(.semibold))
                .foregroundStyle(Theme.Palette.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Theme.Spacing.xs)
        .frame(minHeight: Theme.Size.minTapTarget)
        .contentShape(Rectangle())
    }
}

#Preview {
    NavigationStack { DayDetailView(date: .now) }
}
