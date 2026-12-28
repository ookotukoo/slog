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
                    title: String(localized: "exercises.no_client.title"),
                    subtitle: String(localized: "exercises.no_client.subtitle")
                )
            } else {
                SkeletonListView()
            }
        }
        .navigationTitle("exercises.list.title")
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
                prompt: "exercises.list.search_prompt"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isCreating = true
                    } label: {
                        Image(systemName: "plus")
                            .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                    }
                    .accessibilityLabel("exercises.list.a11y.add")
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
                title: String(localized: "exercises.list.empty.title"),
                subtitle: String(localized: "exercises.list.empty.subtitle"),
                action: .init(title: String(localized: "exercises.list.empty.create")) { isCreating = true }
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
                        title: String(localized: "exercises.list.not_found.title"),
                        subtitle: String(localized: "exercises.list.not_found.subtitle"),
                        action: .init(title: String(localized: "exercises.list.not_found.reset")) { vm.resetFilters() }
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
            .accessibilityHint("exercises.list.a11y.open")
        }
        .listStyle(.insetGrouped)
        .refreshable { await vm.refresh() }
    }
}

#Preview {
    NavigationStack { ExercisesView() }
}
