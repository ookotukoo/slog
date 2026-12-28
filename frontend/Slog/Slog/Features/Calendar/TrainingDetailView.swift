import SwiftUI

/// Точка входа из DayDetail: достаёт общий `APIClient` из окружения и создаёт VM.
struct TrainingDetailView: View {
    let day: DayDetailVM
    let trainingID: Int

    @Environment(\.apiClient) private var apiClient
    @State private var vm: TrainingDetailVM?

    var body: some View {
        Group {
            if let vm {
                TrainingDetailContentView(vm: vm)
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: String(localized: "calendar.load_failed.title"),
                    subtitle: String(localized: "calendar.load_failed.subtitle")
                )
            } else {
                LoadingView()
            }
        }
        .onAppear {
            guard vm == nil, let apiClient else { return }
            vm = TrainingDetailVM(trainingID: trainingID, day: day, service: LiveTrainingService(client: apiClient))
        }
    }
}

private struct TrainingDetailContentView: View {
    @Bindable var vm: TrainingDetailVM

    var body: some View {
        Group {
            if let editor = vm.editor {
                TrainingEditForm(vm: vm, editor: editor)
            } else if let training = vm.training {
                TrainingReadView(vm: vm, training: training)
            } else {
                // Тренировка исчезла после refresh (удалена с другого устройства).
                EmptyStateView(systemImage: "questionmark.circle", title: String(localized: "calendar.training_detail.not_found"))
            }
        }
        .navigationTitle(vm.isEditing
            ? String(localized: "calendar.training_detail.title_editing")
            : String(localized: "calendar.training_detail.title"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(vm.isEditing)
        .errorAlert(Bindable(vm.day).deleteError)
        .alert("calendar.training_detail.delete_alert.title", isPresented: $vm.isDeleteAlertPresented) {
            Button("calendar.training_detail.delete_alert.confirm", role: .destructive) {
                Task { await vm.confirmDelete() }
            }
            Button("calendar.training_detail.delete_alert.cancel", role: .cancel) {}
        } message: {
            Text("calendar.training_detail.delete_alert.message")
        }
        .alert("calendar.training_detail.discard_alert.title", isPresented: $vm.isDiscardAlertPresented) {
            Button("calendar.training_detail.discard_alert.continue", role: .cancel) {}
            Button("calendar.training_detail.discard_alert.discard", role: .destructive) {
                HapticEngine.warning()
                vm.discardChanges()
            }
        } message: {
            Text("calendar.training_detail.discard_alert.message")
        }
    }
}

// MARK: - Просмотр

private struct TrainingReadView: View {
    let vm: TrainingDetailVM
    let training: Training

    var body: some View {
        List {
            Section {
                LabeledContent("calendar.training_detail.duration", value: TrainingFormat.duration(seconds: training.time))
                TrainingMetricsView(training: training)
                    .padding(.vertical, Theme.Spacing.xxs)
                LabeledContent("calendar.training_detail.max_weight", value: TrainingFormat.weight(training.maxWeight))
                LabeledContent("calendar.training_detail.session_load", value: "\(training.sessionLoad)")
            } header: {
                Text(vm.day.title)
            }

            ForEach(Array(training.trainingDetails.enumerated()), id: \.offset) { _, exercise in
                exerciseSection(exercise)
            }

            if let comment = vm.comment {
                Section("calendar.training_detail.comment") {
                    Text(comment)
                }
            }
        }
        .listStyle(.insetGrouped)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("calendar.training_detail.edit_button") { vm.startEditing() }
                    .disabled(vm.day.isDeleting)
            }
        }
    }

    private func exerciseSection(_ exercise: TrainingExercise) -> some View {
        Section {
            ForEach(Array(exercise.sets.sorted { $0.approachNumber < $1.approachNumber }.enumerated()), id: \.offset) { offset, set in
                HStack(alignment: .firstTextBaseline) {
                    Text(String(localized: "calendar.training_detail.set_number", defaultValue: "\(offset + 1)"))
                        .foregroundStyle(Theme.Palette.secondary)
                    Spacer()
                    VStack(alignment: .trailing, spacing: Theme.Spacing.xxs) {
                        Text("\(TrainingFormat.weight(set.weight)) × \(set.repetitions)")
                            .font(Theme.Font.body.monospacedDigit())
                            .foregroundStyle(Theme.Palette.primary)
                        if set.rest > 0 {
                            Text(String(localized: "calendar.training_detail.rest", defaultValue: "\(TrainingSessionFormat.clock(seconds: set.rest))"))
                                .font(Theme.Font.caption.monospacedDigit())
                                .foregroundStyle(Theme.Palette.secondary)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text(vm.exerciseName(for: exercise.exerciseId))
        } footer: {
            if let total = exercise.totalWeightExercise {
                Text(String(localized: "calendar.training_detail.exercise_tonnage", defaultValue: "\(TrainingFormat.weight(total))"))
            }
        }
    }
}

// MARK: - Редактирование

private struct TrainingEditForm: View {
    let vm: TrainingDetailVM
    @Bindable var editor: ActiveTrainingVM

    @FocusState private var focusedField: SetFieldID?
    @FocusState private var isCommentFocused: Bool
    @State private var collapsedExerciseIds: Set<Int> = []
    @State private var isPickerPresented = false
    @State private var exercisePendingRemoval: SessionExercise?

    var body: some View {
        List {
            summarySection
            SessionExerciseSections(
                vm: editor,
                focus: $focusedField,
                collapsedExerciseIds: $collapsedExerciseIds,
                exercisePendingRemoval: $exercisePendingRemoval,
                onAddExercise: { isPickerPresented = true }
            )
            TrainingDraftSections(vm: editor, isCommentFocused: $isCommentFocused)
            deleteSection
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
        .exerciseRemovalAlert($exercisePendingRemoval, vm: editor)
        .toolbar { toolbar }
        .sheet(isPresented: $isPickerPresented) {
            ExercisePickerView(
                title: String(localized: "calendar.training_detail.add_exercise"),
                excludedExerciseIds: Set(editor.exercises.map(\.id)),
                onSelect: { exercise in
                    editor.addExercise(exercise)
                    collapsedExerciseIds.remove(exercise.id)
                }
            )
        }
        .errorAlert($editor.saveError, onRetry: save)
    }

    /// Локальный пересчёт на лету (§5.6); после сохранения экран покажет значения из ответа сервера.
    private var summarySection: some View {
        Section {
            LabeledContent("calendar.training_detail.tonnage", value: TrainingSessionFormat.weight(editor.totalWeight))
            LabeledContent("calendar.training_detail.sets", value: "\(editor.setsCount)")
            if !editor.hasCountedSets {
                InlineFieldError(message: String(localized: "calendar.training_detail.error.no_sets"))
            }
            if editor.hasInvalidRest {
                InlineFieldError(message: String(localized: "calendar.training_detail.error.invalid_rest"))
            }
        } header: {
            Text(vm.day.title)
        }
        .monospacedDigit()
    }

    private var deleteSection: some View {
        Section {
            Button(role: .destructive) {
                clearFocus()
                vm.requestDelete()
            } label: {
                HStack {
                    Label("calendar.training_detail.delete_button", systemImage: "trash")
                    Spacer()
                    if vm.day.isDeleting {
                        ProgressView()
                    }
                }
                .foregroundStyle(Theme.Palette.destructive)
                .frame(minHeight: Theme.Size.minTapTarget)
            }
            .disabled(vm.day.isDeleting || editor.isSaving)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                clearFocus()
                vm.requestExitEditing()
            } label: {
                Label("calendar.training_detail.back", systemImage: "chevron.left")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(editor.isSaving)
            .accessibilityLabel("calendar.training_detail.back.accessibility")
        }
        ToolbarItem(placement: .topBarTrailing) {
            if editor.isSaving {
                ProgressView()
            } else {
                Button(action: save) {
                    Image(systemName: "checkmark")
                        .font(Theme.Font.headline)
                        .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                }
                .disabled(!vm.canSave || vm.day.isDeleting)
                .accessibilityLabel("calendar.training_detail.save.accessibility")
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("calendar.training_detail.keyboard_done") { clearFocus() }
        }
    }

    private func clearFocus() {
        focusedField = nil
        isCommentFocused = false
    }

    private func save() {
        clearFocus()
        Task { await vm.save() }
    }
}
