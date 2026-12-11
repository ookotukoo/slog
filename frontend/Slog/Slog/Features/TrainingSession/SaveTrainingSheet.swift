import SwiftUI

struct SaveTrainingSheet: View {
    @Bindable var vm: ActiveTrainingVM
    let onClose: () -> Void

    @FocusState private var isCommentFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                summarySection
                TrainingDraftSections(vm: vm, isCommentFocused: $isCommentFocused)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Завершить тренировку")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена", action: onClose)
                        .disabled(vm.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if vm.isSaving {
                        ProgressView()
                    } else {
                        Button("Сохранить") { save() }
                            .disabled(!vm.canSave)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Готово") { isCommentFocused = false }
                }
            }
            .errorAlert($vm.saveError, onRetry: save)
        }
        .interactiveDismissDisabled(vm.isSaving)
        .onChange(of: vm.savedTraining) { _, training in
            if training != nil { onClose() }
        }
    }

    private func save() {
        isCommentFocused = false
        Task { await vm.saveDraft() }
    }

    private var summarySection: some View {
        Section {
            LabeledContent("Тоннаж", value: TrainingSessionFormat.weight(vm.totalWeight))
            LabeledContent("Подходы", value: "\(vm.setsCount)")
            LabeledContent("Упражнения", value: "\(vm.exercises.filter { !$0.countedSets.isEmpty }.count)")
            LabeledContent("Время", value: TrainingSessionFormat.clock(seconds: vm.actualTimeAtFinish ?? vm.durationParts.totalSeconds))
            if vm.hasInvalidRest {
                Text("Отдых в каждом подходе — не меньше 1 секунды")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.destructive)
            }
        }
        .monospacedDigit()
    }
}
