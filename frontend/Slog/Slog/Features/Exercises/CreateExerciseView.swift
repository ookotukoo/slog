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
                    Button("exercises.create.save") { save() }
                        .frame(minHeight: Theme.Size.minTapTarget)
                }
            }
            ToolbarItem(placement: .keyboard) {
                HStack {
                    Spacer()
                    Button("exercises.keyboard.done") { focusedField = nil }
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
            TextField("exercises.create.name.placeholder", text: $vm.name)
                .font(Theme.Font.headline)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .focused(focus, equals: .name)
                .frame(minHeight: Theme.Size.minTapTarget)
            if let error = vm.nameError {
                InlineFieldError(message: error)
            }
        } header: {
            Text("exercises.create.name.header")
        }
    }

    @ViewBuilder
    private var typeSection: some View {
        Section {
            if vm.exerciseTypes.isEmpty {
                catalogPlaceholder
            } else {
                Picker("exercises.create.type.picker", selection: $vm.typeId) {
                    Text("exercises.create.type.none").tag(Int?.none)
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
            Text("exercises.create.type.header")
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
            Text("exercises.create.groups.header")
        } footer: {
            Text("exercises.create.groups.footer")
        }
    }

    @ViewBuilder
    private var catalogPlaceholder: some View {
        if let error = vm.catalogError {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                InlineFieldError(message: error.message)
                Button("exercises.create.catalog.retry") { Task { await vm.loadCatalog() } }
                    .frame(minHeight: Theme.Size.minTapTarget)
            }
        } else if vm.isCatalogLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
        } else {
            Text("exercises.create.catalog.empty")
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

    @ScaledMetric(relativeTo: .title3) private var coefficientWidth: CGFloat = 72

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
                .accessibilityHint(isSelected ? String(localized: "exercises.create.group.a11y.remove") : String(localized: "exercises.create.group.a11y.add"))

                if isSelected {
                    TextField("1", text: $coefficientText)
                        .keyboardType(.decimalPad)
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .multilineTextAlignment(.trailing)
                        .frame(width: coefficientWidth)
                        .frame(minHeight: Theme.Size.minTapTarget)
                        .focused(focus, equals: focusValue)
                        .accessibilityLabel(String(localized: "exercises.create.group.a11y.coefficient", defaultValue: "\(group.name)"))
                }
            }
            if let error {
                InlineFieldError(message: error)
            }
        }
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}
