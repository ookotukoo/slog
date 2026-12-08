import SwiftUI

/// Точка входа из календаря: достаёт общий `APIClient` из окружения и создаёт VM.
struct DayDetailView: View {
    let date: Date

    @Environment(\.apiClient) private var apiClient
    @State private var vm: DayDetailVM?

    var body: some View {
        Group {
            if let vm {
                DayDetailContentView(vm: vm)
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: "Не удалось загрузить",
                    subtitle: "Не удалось инициализировать сетевой слой"
                )
            } else {
                LoadingView()
            }
        }
        .navigationTitle(date.formatted(.dateTime.day().month(.wide)))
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

    var body: some View {
        content
            .navigationDestination(item: $vm.selectedTrainingID) { id in
                TrainingDetailView(vm: vm, trainingID: id)
            }
            .errorAlert($vm.refreshError, onRetry: { Task { await vm.refresh() } })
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
                title: "Нет тренировок",
                subtitle: vm.title,
                // Создание тренировки появится в Task 9.
                action: .init(title: "Создать тренировку", isEnabled: false) {}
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
                        .accessibilityHint("Открыть подробности тренировки")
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
                    .accessibilityLabel("Длительность: \(TrainingFormat.duration(seconds: training.time))")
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
