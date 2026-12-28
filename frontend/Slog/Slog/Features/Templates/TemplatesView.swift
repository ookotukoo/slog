import SwiftUI

/// Таб «Шаблоны»: список шаблонов, переход к форме и к справочнику упражнений.
struct TemplatesView: View {
    @Environment(\.apiClient) private var apiClient
    @State private var vm: TemplatesVM?

    var body: some View {
        Group {
            if let vm, let apiClient {
                TemplatesContentView(vm: vm, exercisesService: LiveExercisesService(client: apiClient))
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: String(localized: "templates.load_failed.title"),
                    subtitle: String(localized: "templates.load_failed.subtitle")
                )
            } else {
                SkeletonListView()
            }
        }
        .navigationTitle("templates.list.title")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink {
                    ExercisesView()
                } label: {
                    Image(systemName: "dumbbell")
                        .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                }
                .accessibilityLabel("templates.list.exercises.accessibility")
            }
        }
        .task {
            guard vm == nil, let apiClient else { return }
            let model = TemplatesVM(service: LiveTemplatesService(client: apiClient))
            vm = model
            await model.load()
        }
    }
}

private struct TemplatesContentView: View {
    @Bindable var vm: TemplatesVM
    let exercisesService: any ExercisesService

    @State private var route: TemplateEditVM.Mode?

    var body: some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        route = .create
                    } label: {
                        Image(systemName: "plus")
                            .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                    }
                    .accessibilityLabel("templates.list.create.accessibility")
                }
            }
            .navigationDestination(item: $route) { mode in
                TemplateEditView(mode: mode, parent: vm, exercisesService: exercisesService)
            }
            .alert(
                "templates.list.delete_alert.title",
                isPresented: Binding(
                    get: { vm.pendingDeletion != nil },
                    set: { if !$0 { vm.pendingDeletion = nil } }
                ),
                presenting: vm.pendingDeletion
            ) { template in
                Button("templates.list.delete_alert.confirm", role: .destructive) {
                    Task { await vm.delete(template: template) }
                }
                Button("templates.list.delete_alert.cancel", role: .cancel) {}
            } message: { template in
                Text(String(localized: "templates.list.delete_alert.message", defaultValue: "\(template.name)"))
            }
            .errorAlert($vm.deleteError)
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
                systemImage: "list.bullet.rectangle",
                title: String(localized: "templates.list.empty.title"),
                subtitle: String(localized: "templates.list.empty.subtitle"),
                action: .init(title: String(localized: "templates.list.empty.create_button")) { route = .create }
            )
            .refreshable { await vm.refresh() }
        case .loaded(let templates):
            List(templates) { template in
                Button {
                    route = .edit(templateId: template.id)
                } label: {
                    TemplateRow(name: template.name, exerciseCount: vm.exerciseCount(for: template.id))
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        vm.requestDelete(template)
                    } label: {
                        Label("templates.list.row.delete", systemImage: "trash")
                    }
                    .tint(Theme.Palette.destructive)
                    .disabled(vm.isDeleting)
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await vm.refresh() }
        }
    }
}

private struct TemplateRow: View {
    let name: String
    let exerciseCount: Int

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(name)
                    .font(Theme.Font.headline)
                    .foregroundStyle(Theme.Palette.primary)
                Text(TemplatesFormat.exercisesCount(exerciseCount))
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(Theme.Font.caption.weight(.semibold))
                .foregroundStyle(Theme.Palette.secondary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: Theme.Size.minTapTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("templates.list.row.accessibility_hint")
    }
}

#Preview {
    NavigationStack { TemplatesView() }
}
