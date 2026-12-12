import SwiftUI

/// Шит выбора упражнения: один тап — упражнение добавлено, шит закрыт.
struct TemplateExercisePickerView: View {
    let exercisesService: any ExercisesService
    let isAdded: (Int) -> Bool
    let onPick: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.apiClient) private var apiClient
    @State private var vm: TemplateExercisePickerVM?

    var body: some View {
        NavigationStack {
            Group {
                if let vm {
                    TemplateExercisePickerContentView(vm: vm, isAdded: isAdded, onPick: onPick)
                } else {
                    LoadingView()
                }
            }
            .navigationTitle("Упражнение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
        .task {
            guard vm == nil else { return }
            let model = TemplateExercisePickerVM(
                service: exercisesService,
                catalogService: apiClient.map { LiveExerciseCatalogService(client: $0) }
            )
            vm = model
            await model.load()
        }
    }
}

private struct TemplateExercisePickerContentView: View {
    @Bindable var vm: TemplateExercisePickerVM
    let isAdded: (Int) -> Bool
    let onPick: (Exercise) -> Void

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
            let added = isAdded(exercise.id)
            Button {
                onPick(exercise)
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
                    if added {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Theme.Palette.accent)
                            .accessibilityHidden(true)
                    }
                }
                .frame(minHeight: Theme.Size.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(added)
            .accessibilityValue(added ? "Уже в шаблоне" : "")
        }
        .listStyle(.plain)
    }
}
