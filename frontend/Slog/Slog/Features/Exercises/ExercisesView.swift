import SwiftUI

/// Справочник упражнений. Открывается из навбара «Шаблонов» и живёт в их NavigationStack.
struct ExercisesView: View {
    @Environment(\.apiClient) private var apiClient
    @State private var vm: ExercisesVM?

    var body: some View {
        Group {
            if let vm {
                ExercisesContentView(vm: vm)
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: "Не удалось загрузить",
                    subtitle: "Не удалось инициализировать сетевой слой"
                )
            } else {
                SkeletonListView()
            }
        }
        .navigationTitle("Упражнения")
        .task {
            guard vm == nil, let apiClient else { return }
            let model = ExercisesVM(
                service: LiveExercisesService(client: apiClient),
                catalogService: LiveExerciseCatalogService(client: apiClient)
            )
            vm = model
            await model.load()
        }
    }
}

private struct ExercisesContentView: View {
    @Bindable var vm: ExercisesVM
    @State private var isCreating = false

    var body: some View {
        content
            // displayMode .always: на экране, открытом из «Шаблонов», поле иначе скрыто, пока список не потянуть вниз.
            .searchable(
                text: $vm.searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Поиск упражнений"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isCreating = true
                    } label: {
                        Image(systemName: "plus")
                            .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                    }
                    .accessibilityLabel("Добавить упражнение")
                }
            }
            .navigationDestination(isPresented: $isCreating) {
                CreateExerciseView(vm: ExerciseFormVM(mode: .create, parent: vm))
            }
            .navigationDestination(item: $vm.selectedExerciseID) { id in
                ExerciseDetailView(vm: vm, exerciseID: id)
            }
            .errorAlert($vm.refreshError, onRetry: { Task { await vm.refresh() } })
    }

    @ViewBuilder
    private var content: some View {
        switch vm.state {
        case .idle, .loading:
            SkeletonListView()
        case .error(let error):
            ErrorView(error: error) { Task { await vm.load() } }
                .refreshable { await vm.refresh() }
        case .empty:
            EmptyStateView(
                systemImage: "dumbbell",
                title: "Нет упражнений",
                subtitle: "Добавьте своё упражнение",
                action: .init(title: "Создать упражнение") { isCreating = true }
            )
            .refreshable { await vm.refresh() }
        case .loaded:
            VStack(spacing: 0) {
                MuscleGroupChipsView(
                    groups: vm.filterGroups,
                    selectedId: $vm.selectedMuscleGroupId
                )
                if vm.isNothingFound {
                    EmptyStateView(
                        systemImage: "magnifyingglass",
                        title: "Ничего не найдено",
                        subtitle: "Измените запрос или фильтр",
                        action: .init(title: "Сбросить фильтр") { vm.resetFilters() }
                    )
                    .refreshable { await vm.refresh() }
                } else {
                    list
                }
            }
        }
    }

    private var list: some View {
        List(vm.filteredExercises) { exercise in
            Button {
                vm.selectedExerciseID = exercise.id
            } label: {
                ExerciseCard(exercise: exercise, typeName: vm.typeName(for: exercise.typeOfExerciseId))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Открыть упражнение")
        }
        .listStyle(.insetGrouped)
        .refreshable { await vm.refresh() }
    }
}

#Preview {
    NavigationStack { ExercisesView() }
}
