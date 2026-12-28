import SwiftUI

/// Просмотр и редактирование упражнения. Данные берёт из `ExercisesVM`, чтобы правка и удаление сразу попали в список.
struct ExerciseDetailView: View {
    // @State — чтобы перерисовка родителя не подменила VM и не стёрла ввод.
    @State private var vm: ExerciseDetailVM

    init(vm list: ExercisesVM, exerciseID: Int) {
        _vm = State(initialValue: ExerciseDetailVM(exerciseID: exerciseID, list: list))
    }

    var body: some View {
        Group {
            if let editor = vm.editor {
                ExerciseEditForm(vm: vm, editor: editor)
            } else if let exercise = vm.exercise {
                ExerciseReadView(vm: vm, exercise: exercise)
            } else {
                // Упражнение исчезло после refresh (удалено с другого устройства).
                EmptyStateView(systemImage: "questionmark.circle", title: String(localized: "exercises.detail.not_found"))
            }
        }
        .navigationTitle(vm.editor?.title ?? String(localized: "exercises.detail.title"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(vm.isEditing)
        .errorAlert(Bindable(vm.list).deleteError)
        .alert("exercises.detail.delete_alert.title", isPresented: $vm.isDeleteAlertPresented) {
            Button("exercises.detail.delete_alert.confirm", role: .destructive) {
                Task { await vm.confirmDelete() }
            }
            Button("exercises.detail.delete_alert.cancel", role: .cancel) {}
        } message: {
            Text("exercises.detail.delete_alert.message \(vm.exercise?.name ?? "")")
        }
        .alert("exercises.detail.discard_alert.title", isPresented: $vm.isDiscardAlertPresented) {
            Button("exercises.detail.discard_alert.continue", role: .cancel) {}
            Button("exercises.detail.discard_alert.discard", role: .destructive) {
                HapticEngine.warning()
                vm.discardChanges()
            }
        } message: {
            Text("exercises.detail.discard_alert.message")
        }
    }
}

// MARK: - Просмотр

private struct ExerciseReadView: View {
    let vm: ExerciseDetailVM
    let exercise: Exercise

    var body: some View {
        List {
            Section {
                Text(exercise.name)
                    .font(Theme.Font.title)
                    .foregroundStyle(Theme.Palette.primary)
                LabeledContent("exercises.detail.type", value: vm.list.typeName(for: exercise.typeOfExerciseId))
                if exercise.isGlobal {
                    Label("exercises.detail.system_readonly", systemImage: "globe")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Palette.secondary)
                }
            }

            Section("exercises.detail.muscle_groups") {
                if exercise.muscleGroupInExercise.isEmpty {
                    Text("exercises.detail.muscle_groups.none")
                        .foregroundStyle(Theme.Palette.secondary)
                }
                ForEach(exercise.muscleGroupInExercise) { group in
                    LabeledContent(group.name, value: CoefficientFormat.string(group.coefficient))
                        .accessibilityLabel(String(localized: "exercises.detail.a11y.group_coefficient", defaultValue: "\(group.name) \(CoefficientFormat.string(group.coefficient))"))
                }
            }
        }
        .listStyle(.insetGrouped)
        .toolbar {
            if vm.canEdit {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("exercises.detail.edit") { vm.startEditing() }
                }
            }
        }
    }
}

// MARK: - Редактирование

private struct ExerciseEditForm: View {
    let vm: ExerciseDetailVM
    @Bindable var editor: ExerciseFormVM

    @FocusState private var focusedField: ExerciseFormField?

    private var isBusy: Bool { editor.isSaving || vm.list.isDeleting }

    var body: some View {
        Form {
            ExerciseFormSections(vm: editor, focus: $focusedField)
            deleteSection
        }
        .disabled(isBusy)
        .toolbar { toolbar }
        .errorAlert($editor.saveError)
        .task { await editor.loadCatalog() }
    }

    private var deleteSection: some View {
        Section {
            Button(role: .destructive) {
                focusedField = nil
                vm.requestDelete()
            } label: {
                HStack {
                    Label("exercises.detail.delete", systemImage: "trash")
                    Spacer()
                    if vm.list.isDeleting {
                        ProgressView()
                    }
                }
                .foregroundStyle(Theme.Palette.destructive)
                .frame(minHeight: Theme.Size.minTapTarget)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                focusedField = nil
                vm.requestExitEditing()
            } label: {
                Label("exercises.detail.back", systemImage: "chevron.left")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(isBusy)
            .accessibilityLabel("exercises.detail.a11y.back")
        }
        ToolbarItem(placement: .topBarTrailing) {
            if editor.isSaving {
                ProgressView()
            } else {
                Button {
                    focusedField = nil
                    Task { await vm.save() }
                } label: {
                    Image(systemName: "checkmark")
                        .font(Theme.Font.headline)
                        .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                }
                .disabled(isBusy)
                .accessibilityLabel("exercises.detail.a11y.save")
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("exercises.keyboard.done") { focusedField = nil }
        }
    }
}
