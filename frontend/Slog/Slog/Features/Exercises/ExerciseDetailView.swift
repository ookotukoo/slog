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
                EmptyStateView(systemImage: "questionmark.circle", title: "Упражнение не найдено")
            }
        }
        .navigationTitle(vm.editor?.title ?? "Упражнение")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(vm.isEditing)
        .errorAlert(Bindable(vm.list).deleteError)
        .alert("Удалить упражнение?", isPresented: $vm.isDeleteAlertPresented) {
            Button("Удалить", role: .destructive) {
                Task { await vm.confirmDelete() }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("«\(vm.exercise?.name ?? "")» будет удалено без возможности восстановления.")
        }
        .alert("Отменить изменения?", isPresented: $vm.isDiscardAlertPresented) {
            Button("Продолжить редактирование", role: .cancel) {}
            Button("Выйти без сохранения", role: .destructive) {
                HapticEngine.warning()
                vm.discardChanges()
            }
        } message: {
            Text("Внесённые изменения не сохранятся.")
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
                LabeledContent("Тип", value: vm.list.typeName(for: exercise.typeOfExerciseId))
                if exercise.isGlobal {
                    Label("Системное упражнение — только просмотр", systemImage: "globe")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Palette.secondary)
                }
            }

            Section("Группы мышц") {
                if exercise.muscleGroupInExercise.isEmpty {
                    Text("Не указаны")
                        .foregroundStyle(Theme.Palette.secondary)
                }
                ForEach(exercise.muscleGroupInExercise) { group in
                    LabeledContent(group.name, value: CoefficientFormat.string(group.coefficient))
                        .accessibilityLabel("\(group.name), коэффициент \(CoefficientFormat.string(group.coefficient))")
                }
            }
        }
        .listStyle(.insetGrouped)
        .toolbar {
            if vm.canEdit {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Редактировать") { vm.startEditing() }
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
                    Label("Удалить", systemImage: "trash")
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
                Label("Назад", systemImage: "chevron.left")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(isBusy)
            .accessibilityLabel("Вернуться назад")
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
                .accessibilityLabel("Сохранить")
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Готово") { focusedField = nil }
        }
    }
}
