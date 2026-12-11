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
                TemplateEditContentView(vm: vm, exercisesService: exercisesService)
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
    let exercisesService: any ExercisesService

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
                TemplateExercisePickerView(exercisesService: exercisesService, isAdded: vm.containsExercise(id:)) { exercise in
                    vm.addExercise(exercise)
                    isPickerPresented = false
                }
            }
            .alert("Отменить изменения?", isPresented: $vm.isDiscardAlertPresented) {
                Button("Продолжить редактирование", role: .cancel) {}
                Button("Выйти без сохранения", role: .destructive) {
                    vm.discardChanges()
                }
            } message: {
                Text("Внесённые изменения не сохранятся.")
            }
            .alert("Удалить шаблон?", isPresented: $vm.isDeleteAlertPresented) {
                Button("Удалить", role: .destructive) {
                    Task { await vm.delete() }
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Шаблон будет удалён без возможности восстановления.")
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
                title: "Шаблон не найден",
                subtitle: "Возможно, он уже удалён"
            )
        case .loaded:
            form
        }
    }

    private var form: some View {
        List {
            Section {
                TextField("Например, «Ноги и спина»", text: $vm.name)
                    .font(Theme.Font.headline)
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .frame(minHeight: Theme.Size.minTapTarget)
            } header: {
                Text("Название")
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
                    Label("Добавить упражнение", systemImage: "plus.circle.fill")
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
                            Label("Удалить", systemImage: "trash")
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
                            Label("Удалить", systemImage: "trash")
                        }
                        .tint(Theme.Palette.destructive)
                    }
                }
            }

            Button {
                vm.addSet(exerciseId: exercise.exerciseId)
            } label: {
                Label("Подход", systemImage: "plus")
                    .frame(minHeight: Theme.Size.minTapTarget)
            }
            .accessibilityLabel("Добавить подход: \(vm.exerciseName(for: exercise.exerciseId))")
        }
    }

    private var deleteSection: some View {
        Section {
            Button(role: .destructive) {
                clearFocus()
                vm.requestDelete()
            } label: {
                HStack {
                    Label("Удалить шаблон", systemImage: "trash")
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
                Label("Назад", systemImage: "chevron.left")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(vm.isBusy)
            .accessibilityLabel("Вернуться назад")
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
            Text("Подход \(number)")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Palette.secondary)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Theme.Spacing.xs))
                : AnyLayout(HStackLayout(spacing: Theme.Spacing.xs))
            layout {
                TemplateNumberField(
                    value: set.weight,
                    unit: "кг",
                    keyboard: .decimalPad,
                    accessibilityName: "Вес, подход \(number)",
                    isRequired: false,
                    format: { TemplateNumberFormat.weightText($0) },
                    parse: { TemplateNumberFormat.parseWeight($0) },
                    onChange: onWeight,
                    fieldID: TemplateFieldID(setId: set.id, kind: .weight),
                    focus: focus
                )
                TemplateNumberField(
                    value: set.repetitions,
                    unit: "повт.",
                    keyboard: .numberPad,
                    accessibilityName: "Повторения, подход \(number)",
                    isRequired: true,
                    format: { "\($0)" },
                    parse: { TemplateNumberFormat.parseInt($0) },
                    onChange: onRepetitions,
                    fieldID: TemplateFieldID(setId: set.id, kind: .repetitions),
                    focus: focus
                )
                TemplateNumberField(
                    value: set.rest,
                    unit: "с",
                    keyboard: .numberPad,
                    accessibilityName: "Отдых в секундах, подход \(number)",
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
