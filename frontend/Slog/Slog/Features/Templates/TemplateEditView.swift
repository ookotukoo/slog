import SwiftUI

/// Форма шаблона: создание и редактирование. Открывается из списка и закрывается после сохранения,
/// удаления или выхода — по `vm.isFinished`.
struct TemplateEditView: View {
    let mode: TemplateEditVM.Mode
    let parent: TemplatesVM
    let exercisesService: any ExercisesService

    @State private var vm: TemplateEditVM?

    var body: some View {
        Group {
            if let vm {
                TemplateEditContentView(vm: vm)
            } else {
                LoadingView()
            }
        }
        .task {
            guard vm == nil else { return }
            let model = TemplateEditVM(
                mode: mode,
                service: parent.templatesService,
                exercisesService: exercisesService,
                onChange: { [parent] in await parent.refresh() }
            )
            vm = model
            await model.load()
        }
    }
}

private struct TemplateEditContentView: View {
    @Bindable var vm: TemplateEditVM

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: TemplateFieldID?
    @FocusState private var isNameFocused: Bool
    @State private var isPickerPresented = false

    var body: some View {
        content
            .navigationTitle(vm.title)
            .navigationBarTitleDisplayMode(.inline)
            // Системный «Назад» и свайп назад обошли бы проверку несохранённых изменений.
            .navigationBarBackButtonHidden(true)
            .toolbar { toolbar }
            .sheet(isPresented: $isPickerPresented) {
                ExercisePickerView(
                    title: String(localized: "templates.edit.picker.title"),
                    excludedExerciseIds: Set(vm.exercises.map(\.exerciseId)),
                    onSelect: { exercise in vm.addExercise(exercise) }
                )
            }
            .alert("templates.edit.discard_alert.title", isPresented: $vm.isDiscardAlertPresented) {
                Button("templates.edit.discard_alert.continue", role: .cancel) {}
                Button("templates.edit.discard_alert.discard", role: .destructive) {
                    HapticEngine.warning()
                    vm.discardChanges()
                }
            } message: {
                Text("templates.edit.discard_alert.message")
            }
            .alert("templates.edit.delete_alert.title", isPresented: $vm.isDeleteAlertPresented) {
                Button("templates.edit.delete_alert.confirm", role: .destructive) {
                    Task { await vm.delete() }
                }
                Button("templates.edit.delete_alert.cancel", role: .cancel) {}
            } message: {
                Text("templates.edit.delete_alert.message")
            }
            .errorAlert($vm.saveError, onRetry: save)
            .errorAlert($vm.deleteError)
            .onChange(of: vm.isFinished) { _, finished in
                if finished { dismiss() }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch vm.state {
        case .idle, .loading:
            LoadingView()
        case .error(let error):
            ErrorView(error: error) { Task { await vm.load() } }
        case .empty:
            EmptyStateView(
                systemImage: "questionmark.circle",
                title: String(localized: "templates.edit.not_found.title"),
                subtitle: String(localized: "templates.edit.not_found.subtitle")
            )
        case .loaded:
            form
        }
    }

    private var form: some View {
        List {
            Section {
                TextField("templates.edit.name.placeholder", text: $vm.name)
                    .font(Theme.Font.headline)
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .frame(minHeight: Theme.Size.minTapTarget)
            } header: {
                Text("templates.edit.name.header")
            } footer: {
                validationFooter
            }

            ForEach(vm.exercises) { exercise in
                exerciseSection(exercise)
            }

            Section {
                Button {
                    clearFocus()
                    isPickerPresented = true
                } label: {
                    Label("templates.edit.add_exercise", systemImage: "plus.circle.fill")
                        .font(Theme.Font.headline)
                        .frame(minHeight: Theme.Size.minTapTarget)
                }
                .disabled(vm.isBusy)
            }

            if vm.isEditMode {
                deleteSection
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private var validationFooter: some View {
        // Пустые повторения и отдых показывает красная рамка у самого поля — не дублируем.
        let issues = vm.validationIssues.filter { $0 != .missingRequiredFields }
        if !issues.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                ForEach(issues, id: \.self) { issue in
                    Text(issue.message)
                }
            }
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.Palette.secondary)
        }
    }

    private func exerciseSection(_ exercise: TemplateExerciseDraft) -> some View {
        Section {
            Text(vm.exerciseName(for: exercise.exerciseId))
                .font(Theme.Font.headline)
                .foregroundStyle(Theme.Palette.primary)
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget, alignment: .leading)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if vm.canRemoveExercise {
                        Button {
                            clearFocus()
                            vm.removeExercise(id: exercise.exerciseId)
                        } label: {
                            Label("templates.edit.swipe_delete", systemImage: "trash")
                        }
                        .tint(Theme.Palette.destructive)
                    }
                }

            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { offset, set in
                TemplateSetRow(
                    number: offset + 1,
                    set: set,
                    focus: $focusedField,
                    onWeight: { vm.updateWeight(exerciseId: exercise.exerciseId, setId: set.id, $0) },
                    onRepetitions: { vm.updateRepetitions(exerciseId: exercise.exerciseId, setId: set.id, $0) },
                    onRest: { vm.updateRest(exerciseId: exercise.exerciseId, setId: set.id, $0) }
                )
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if vm.canRemoveSet(exerciseId: exercise.exerciseId) {
                        Button {
                            clearFocus()
                            vm.removeSet(exerciseId: exercise.exerciseId, setId: set.id)
                        } label: {
                            Label("templates.edit.swipe_delete", systemImage: "trash")
                        }
                        .tint(Theme.Palette.destructive)
                    }
                }
            }

            Button {
                vm.addSet(exerciseId: exercise.exerciseId)
            } label: {
                Label("templates.edit.add_set", systemImage: "plus")
                    .frame(minHeight: Theme.Size.minTapTarget)
            }
            .accessibilityLabel(String(localized: "templates.edit.add_set.accessibility", defaultValue: "\(vm.exerciseName(for: exercise.exerciseId))"))
        }
    }

    private var deleteSection: some View {
        Section {
            Button(role: .destructive) {
                clearFocus()
                vm.requestDelete()
            } label: {
                HStack {
                    Label("templates.edit.delete_button", systemImage: "trash")
                    Spacer()
                    if vm.isDeleting {
                        ProgressView()
                    }
                }
                .foregroundStyle(Theme.Palette.destructive)
                .frame(minHeight: Theme.Size.minTapTarget)
            }
            .disabled(vm.isBusy)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                clearFocus()
                vm.requestExit()
            } label: {
                Label("templates.edit.back", systemImage: "chevron.left")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(vm.isBusy)
            .accessibilityLabel("templates.edit.back.accessibility")
        }
        ToolbarItem(placement: .topBarTrailing) {
            if vm.isSaving {
                ProgressView()
            } else {
                Button(action: save) {
                    Image(systemName: "checkmark")
                        .font(Theme.Font.headline)
                        .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                }
                .disabled(!vm.canSave)
                .accessibilityLabel("templates.edit.save.accessibility")
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("templates.edit.keyboard_done") { clearFocus() }
        }
    }

    private func clearFocus() {
        focusedField = nil
        isNameFocused = false
    }

    private func save() {
        clearFocus()
        Task { await vm.save() }
    }
}

/// Плановый подход: вес, повторения, отдых. На крупных шрифтах поля встают в столбик.
private struct TemplateSetRow: View {
    let number: Int
    let set: TemplateSetDraft
    var focus: FocusState<TemplateFieldID?>.Binding
    let onWeight: (Double?) -> Void
    let onRepetitions: (Int?) -> Void
    let onRest: (Int?) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(String(localized: "templates.edit.set_number", defaultValue: "\(number)"))
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Palette.secondary)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Theme.Spacing.xs))
                : AnyLayout(HStackLayout(spacing: Theme.Spacing.xs))
            layout {
                TemplateNumberField(
                    value: set.weight,
                    unit: String(localized: "templates.edit.set.weight_unit"),
                    keyboard: .decimalPad,
                    accessibilityName: String(localized: "templates.edit.set.weight_accessibility", defaultValue: "\(number)"),
                    isRequired: false,
                    format: { TemplateNumberFormat.weightText($0) },
                    parse: { TemplateNumberFormat.parseWeight($0) },
                    onChange: onWeight,
                    fieldID: TemplateFieldID(setId: set.id, kind: .weight),
                    focus: focus
                )
                TemplateNumberField(
                    value: set.repetitions,
                    unit: String(localized: "templates.edit.set.reps_unit"),
                    keyboard: .numberPad,
                    accessibilityName: String(localized: "templates.edit.set.reps_accessibility", defaultValue: "\(number)"),
                    isRequired: true,
                    format: { "\($0)" },
                    parse: { TemplateNumberFormat.parseInt($0) },
                    onChange: onRepetitions,
                    fieldID: TemplateFieldID(setId: set.id, kind: .repetitions),
                    focus: focus
                )
                TemplateNumberField(
                    value: set.rest,
                    unit: String(localized: "templates.edit.set.rest_unit"),
                    keyboard: .numberPad,
                    accessibilityName: String(localized: "templates.edit.set.rest_accessibility", defaultValue: "\(number)"),
                    isRequired: true,
                    format: { "\($0)" },
                    parse: { TemplateNumberFormat.parseInt($0) },
                    onChange: onRest,
                    fieldID: TemplateFieldID(setId: set.id, kind: .rest),
                    focus: focus
                )
            }
        }
        .padding(.vertical, Theme.Spacing.xxs)
    }
}
