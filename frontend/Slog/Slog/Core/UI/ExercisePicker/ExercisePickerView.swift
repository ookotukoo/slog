import SwiftUI

/// Шит выбора упражнения: один тап — `onSelect`, шит закрывается сам.
/// Упражнения из `excludedExerciseIds` помечены галочкой и неактивны.
struct ExercisePickerView: View {
    let title: String
    let excludedExerciseIds: Set<Int>
    let onSelect: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.apiClient) private var apiClient
    @State private var vm: ExercisePickerVM?

    var body: some View {
        NavigationStack {
            Group {
                if let vm {
                    ExercisePickerContentView(vm: vm) { exercise in
                        if vm.select(exercise) { dismiss() }
                    }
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
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
        .task {
            guard vm == nil, let apiClient else { return }
            let model = ExercisePickerVM(
                service: LiveExercisesService(client: apiClient),
                catalogService: LiveExerciseCatalogService(client: apiClient),
                excludedExerciseIds: excludedExerciseIds,
                onSelect: onSelect
            )
            vm = model
            await model.load()
        }
    }
}

private struct ExercisePickerContentView: View {
    @Bindable var vm: ExercisePickerVM
    let onTap: (Exercise) -> Void

    var body: some View {
        content
            .searchable(
                text: $vm.searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Поиск упражнений"
            )
    }

    @ViewBuilder
    private var content: some View {
        switch vm.state {
        case .idle, .loading:
            SkeletonListView()
        case .error(let error):
            ErrorView(error: error) { Task { await vm.load() } }
        case .empty:
            EmptyStateView(
                systemImage: "dumbbell",
                title: "Нет упражнений",
                subtitle: "Создайте упражнение в разделе «Шаблоны» → «Упражнения»"
            )
        case .loaded:
            VStack(spacing: 0) {
                MuscleGroupChipsView(groups: vm.filterGroups, selectedId: $vm.selectedMuscleGroupId)
                if vm.isNothingFound {
                    EmptyStateView(
                        systemImage: "magnifyingglass",
                        title: "Ничего не найдено",
                        subtitle: "Измените запрос или фильтр",
                        action: .init(title: "Сбросить фильтр") { vm.resetFilters() }
                    )
                } else {
                    list
                }
            }
        }
    }

    private var list: some View {
        List(vm.filteredExercises) { exercise in
            let excluded = vm.isExcluded(exercise)
            Button {
                onTap(exercise)
            } label: {
                HStack(spacing: Theme.Spacing.s) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        Text(exercise.name)
                            .font(Theme.Font.headline)
                            .foregroundStyle(Theme.Palette.primary)
                        if !exercise.muscleGroupInExercise.isEmpty {
                            Text(exercise.muscleGroupInExercise.map(\.name).joined(separator: ", "))
                                .font(Theme.Font.caption)
                                .foregroundStyle(Theme.Palette.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    if excluded {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Theme.Palette.accent)
                            .accessibilityHidden(true)
                    }
                }
                .frame(minHeight: Theme.Size.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(excluded)
            .accessibilityValue(excluded ? "Уже добавлено" : "")
        }
        .listStyle(.plain)
    }
}
