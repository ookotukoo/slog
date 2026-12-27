import SwiftUI

/// Форма создания упражнения. Редактирование — в `ExerciseDetailView`, поля общие (`ExerciseFormSections`).
/// `is_global` в форме нет: пользователь создаёт только свои упражнения.
struct CreateExerciseView: View {
    // @State — чтобы перерисовка родителя не подменила VM и не стёрла ввод.
    @State private var vm: ExerciseFormVM
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: ExerciseFormField?

    init(vm: ExerciseFormVM) {
        _vm = State(initialValue: vm)
    }

    var body: some View {
        Form {
            ExerciseFormSections(vm: vm, focus: $focusedField)
        }
        .navigationTitle(vm.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if vm.isSaving {
                    ProgressView()
                } else {
                    Button("Сохранить") { save() }
                        .frame(minHeight: Theme.Size.minTapTarget)
                }
            }
            ToolbarItem(placement: .keyboard) {
                HStack {
                    Spacer()
                    Button("Готово") { focusedField = nil }
                }
            }
        }
        .disabled(vm.isSaving)
        .errorAlert($vm.saveError)
        .task { await vm.loadCatalog() }
    }

    private func save() {
        focusedField = nil
        Task {
            guard await vm.save() else {
                HapticEngine.error()
                return
            }
            HapticEngine.success()
            dismiss()
        }
    }
}

enum ExerciseFormField: Hashable {
    case name
    case coefficient(Int)
}

/// Поля упражнения для `Form`: общие для создания и редактирования.
struct ExerciseFormSections: View {
    @Bindable var vm: ExerciseFormVM
    var focus: FocusState<ExerciseFormField?>.Binding

    var body: some View {
        nameSection
        typeSection
        groupsSection
    }

    private var nameSection: some View {
        Section {
            TextField("Например, жим лёжа", text: $vm.name)
                .font(Theme.Font.headline)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .focused(focus, equals: .name)
                .frame(minHeight: Theme.Size.minTapTarget)
            if let error = vm.nameError {
                InlineFieldError(message: error)
            }
        } header: {
            Text("Название")
        }
    }

    @ViewBuilder
    private var typeSection: some View {
        Section {
            if vm.exerciseTypes.isEmpty {
                catalogPlaceholder
            } else {
                Picker("Тип", selection: $vm.typeId) {
                    Text("Не выбран").tag(Int?.none)
                    ForEach(vm.exerciseTypes) { type in
                        Text(type.name).tag(Int?.some(type.id))
                    }
                }
                .frame(minHeight: Theme.Size.minTapTarget)
            }
            if let error = vm.typeError {
                InlineFieldError(message: error)
            }
        } header: {
            Text("Тип упражнения")
        }
    }

    @ViewBuilder
    private var groupsSection: some View {
        Section {
            if vm.muscleGroups.isEmpty {
                catalogPlaceholder
            }
            ForEach(vm.muscleGroups) { group in
                MuscleGroupRow(
                    group: group,
                    isSelected: vm.isSelected(group),
                    coefficientText: Binding(
                        get: { vm.coefficientTexts[group.id] ?? "" },
                        set: { vm.setCoefficientText($0, for: group) }
                    ),
                    error: vm.coefficientErrors[group.id],
                    focus: focus,
                    focusValue: .coefficient(group.id),
                    onToggle: { vm.toggle(group) }
                )
            }
            if let error = vm.groupsError {
                InlineFieldError(message: error)
            }
        } header: {
            Text("Группы мышц")
        } footer: {
            Text("Коэффициент — доля участия группы в упражнении, больше 0 и не больше 1. Например, 1 — основная, 0,5 — вспомогательная.")
        }
    }

    @ViewBuilder
    private var catalogPlaceholder: some View {
        if let error = vm.catalogError {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                InlineFieldError(message: error.message)
                Button("Повторить") { Task { await vm.loadCatalog() } }
                    .frame(minHeight: Theme.Size.minTapTarget)
            }
        } else if vm.isCatalogLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
        } else {
            Text("Справочник пуст")
                .foregroundStyle(Theme.Palette.secondary)
        }
    }
}

private struct MuscleGroupRow<Field: Hashable>: View {
    let group: MuscleGroup
    let isSelected: Bool
    @Binding var coefficientText: String
    let error: String?
    var focus: FocusState<Field?>.Binding
    let focusValue: Field
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(spacing: Theme.Spacing.s) {
                Button(action: onToggle) {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? Theme.Palette.accent : Theme.Palette.secondary)
                        Text(group.name)
                            .foregroundStyle(Theme.Palette.primary)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: Theme.Size.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(group.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityHint(isSelected ? "Убрать группу" : "Добавить группу")

                if isSelected {
                    TextField("1", text: $coefficientText)
                        .keyboardType(.decimalPad)
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .multilineTextAlignment(.trailing)
                        .frame(width: 72, height: Theme.Size.minTapTarget)
                        .focused(focus, equals: focusValue)
                        .accessibilityLabel("Коэффициент для группы \(group.name)")
                }
            }
            if let error {
                InlineFieldError(message: error)
            }
        }
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// Инлайн-ошибка поля. `InlineErrorText` из Auth не переиспользуем — фичи не зависят друг от друга.
private struct InlineFieldError: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle.fill")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.Palette.destructive)
            .fixedSize(horizontal: false, vertical: true)
    }
}
