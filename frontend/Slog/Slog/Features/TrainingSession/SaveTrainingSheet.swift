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
            .navigationTitle("training.save.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("training.common.cancel", action: onClose)
                        .disabled(vm.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if vm.isSaving {
                        ProgressView()
                    } else {
                        Button("training.save.button") { save() }
                            .disabled(!vm.canSave)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("training.common.done") { isCommentFocused = false }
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
            LabeledContent("training.summary.tonnage", value: TrainingSessionFormat.weight(vm.totalWeight))
            LabeledContent("training.summary.sets", value: "\(vm.setsCount)")
            LabeledContent("training.summary.exercises", value: "\(vm.exercises.filter { !$0.countedSets.isEmpty }.count)")
            LabeledContent("training.summary.time", value: TrainingSessionFormat.clock(seconds: vm.actualTimeAtFinish ?? vm.durationParts.totalSeconds))
            if vm.hasInvalidRest {
                InlineFieldError(message: String(localized: "training.save.error.rest_each_min"))
            }
        }
        .monospacedDigit()
    }
}
