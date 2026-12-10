import SwiftUI

/// Выбор упражнения в сессию: один тап — упражнение добавлено, шит закрыт.
struct ExercisePickerView: View {
    let apiClient: APIClient?
    let isAdded: (Int) -> Bool
    let onPick: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var vm: ExercisePickerVM?

    var body: some View {
        NavigationStack {
            Group {
                if let vm {
                    ExercisePickerContentView(vm: vm, isAdded: isAdded, onPick: onPick)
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
            .navigationTitle("Упражнение")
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
                catalogService: LiveExerciseCatalogService(client: apiClient)
            )
            vm = model
            await model.load()
        }
    }
}

private struct ExercisePickerContentView: View {
    @Bindable var vm: ExercisePickerVM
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
                PickerMuscleGroupChips(groups: vm.filterGroups, selectedId: $vm.selectedMuscleGroupId)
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
            .accessibilityValue(added ? "Уже в тренировке" : "")
        }
        .listStyle(.plain)
    }
}

/// Локальная копия чипов из Exercises: фича Exercises не должна быть зависимостью сессии.
private struct PickerMuscleGroupChips: View {
    let groups: [MuscleGroup]
    @Binding var selectedId: Int?

    var body: some View {
        if !groups.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.xs) {
                    chip(title: "Все", isSelected: selectedId == nil, label: "Все группы мышц") {
                        selectedId = nil
                    }
                    ForEach(groups) { group in
                        chip(title: group.name, isSelected: selectedId == group.id, label: "Фильтр: \(group.name)") {
                            selectedId = selectedId == group.id ? nil : group.id
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.xs)
            }
            .sensoryFeedback(.selection, trigger: selectedId)
        }
    }

    private func chip(title: String, isSelected: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.Font.body)
                .padding(.horizontal, Theme.Spacing.m)
                .frame(minHeight: Theme.Size.minTapTarget)
                .background(Capsule().fill(isSelected ? Theme.Palette.accent : Color(.secondarySystemFill)))
                .foregroundStyle(isSelected ? Color.white : Theme.Palette.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
