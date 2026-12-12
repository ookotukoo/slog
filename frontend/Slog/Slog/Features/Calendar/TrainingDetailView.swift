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
                    title: "Не удалось загрузить",
                    subtitle: "Не удалось инициализировать сетевой слой"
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
                EmptyStateView(systemImage: "questionmark.circle", title: "Тренировка не найдена")
            }
        }
        .navigationTitle(vm.isEditing ? "Редактирование" : "Тренировка")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(vm.isEditing)
        .errorAlert(Bindable(vm.day).deleteError)
        .alert("Удалить тренировку?", isPresented: $vm.isDeleteAlertPresented) {
            Button("Удалить", role: .destructive) {
                Task { await vm.confirmDelete() }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Тренировка будет удалена без возможности восстановления.")
        }
        .alert("Отменить изменения?", isPresented: $vm.isDiscardAlertPresented) {
            Button("Продолжить редактирование", role: .cancel) {}
            Button("Выйти без сохранения", role: .destructive) {
                vm.discardChanges()
            }
        } message: {
            Text("Внесённые изменения не сохранятся.")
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
                LabeledContent("Длительность", value: TrainingFormat.duration(seconds: training.time))
                TrainingMetricsView(training: training)
                    .padding(.vertical, Theme.Spacing.xxs)
                LabeledContent("Макс. вес", value: TrainingFormat.weight(training.maxWeight))
                LabeledContent("Нагрузка сессии", value: "\(training.sessionLoad)")
            } header: {
                Text(vm.day.title)
            }

            ForEach(Array(training.trainingDetails.enumerated()), id: \.offset) { _, exercise in
                exerciseSection(exercise)
            }

            if let comment = vm.comment {
                Section("Комментарий") {
                    Text(comment)
                }
            }
        }
        .listStyle(.insetGrouped)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Редактировать") { vm.startEditing() }
                    .disabled(vm.day.isDeleting)
            }
        }
    }

    private func exerciseSection(_ exercise: TrainingExercise) -> some View {
        Section {
            ForEach(Array(exercise.sets.sorted { $0.approachNumber < $1.approachNumber }.enumerated()), id: \.offset) { offset, set in
                HStack(alignment: .firstTextBaseline) {
                    Text("Подход \(offset + 1)")
                        .foregroundStyle(Theme.Palette.secondary)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(TrainingFormat.weight(set.weight)) × \(set.repetitions)")
                            .font(Theme.Font.body.monospacedDigit())
                            .foregroundStyle(Theme.Palette.primary)
                        if set.rest > 0 {
                            Text("Отдых \(TrainingSessionFormat.clock(seconds: set.rest))")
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
                Text("Тоннаж: \(TrainingFormat.weight(total))")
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
                title: "Добавить упражнение",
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
            LabeledContent("Тоннаж", value: TrainingSessionFormat.weight(editor.totalWeight))
            LabeledContent("Подходы", value: "\(editor.setsCount)")
            if !editor.hasCountedSets {
                Text("Добавьте хотя бы один подход")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.destructive)
            }
            if editor.hasInvalidRest {
                Text("Отдых в каждом подходе — не меньше 1 секунды")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.destructive)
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
                    Label("Удалить тренировку", systemImage: "trash")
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
                Label("Назад", systemImage: "chevron.left")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(editor.isSaving)
            .accessibilityLabel("Вернуться назад")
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
                .accessibilityLabel("Сохранить")
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Готово") { clearFocus() }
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
