import SwiftUI

/// Выбор шаблона для новой тренировки: один тап — тренировка с упражнениями шаблона.
struct TemplatePickerView: View {
    let apiClient: APIClient?
    /// Шаблон и названия его упражнений.
    let onPick: (TrainingTemplate, @escaping (Int) -> String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var vm: TemplatePickerVM?

    var body: some View {
        NavigationStack {
            Group {
                if let vm {
                    TemplatePickerContentView(vm: vm, onPick: onPick)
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
            .navigationTitle("Шаблон")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
        .task {
            guard vm == nil, let apiClient else { return }
            let model = TemplatePickerVM(
                service: LiveTemplatesService(client: apiClient),
                exercisesService: LiveExercisesService(client: apiClient)
            )
            vm = model
            await model.load()
        }
    }
}

private struct TemplatePickerContentView: View {
    let vm: TemplatePickerVM
    let onPick: (TrainingTemplate, @escaping (Int) -> String) -> Void

    var body: some View {
        switch vm.state {
        case .idle, .loading:
            SkeletonListView()
        case .error(let error):
            ErrorView(error: error) { Task { await vm.load() } }
        case .empty:
            EmptyStateView(
                systemImage: "list.bullet.rectangle",
                title: "Нет шаблонов",
                subtitle: "Шаблоны появятся в разделе «Шаблоны»",
                // Управление шаблонами — Task 11.
                action: .init(title: "Создать шаблон", isEnabled: false) {}
            )
        case .loaded(let templates):
            List(templates) { template in
                Button {
                    onPick(template, vm.exerciseName(for:))
                } label: {
                    HStack {
                        Text(template.name)
                            .font(Theme.Font.headline)
                            .foregroundStyle(Theme.Palette.primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(Theme.Font.caption.weight(.semibold))
                            .foregroundStyle(Theme.Palette.secondary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: Theme.Size.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Начать тренировку по шаблону")
            }
            .listStyle(.plain)
        }
    }
}
