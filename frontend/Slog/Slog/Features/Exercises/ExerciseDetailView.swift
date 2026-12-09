import SwiftUI

/// Просмотр упражнения. Данные берёт из `ExercisesVM`, чтобы правка и удаление сразу попали в список.
struct ExerciseDetailView: View {
    @Bindable var vm: ExercisesVM
    let exerciseID: Int

    @State private var isDeleteConfirmationPresented = false

    var body: some View {
        Group {
            if let exercise = vm.exercise(id: exerciseID) {
                content(exercise)
            } else {
                // Упражнение исчезло после refresh (удалено с другого устройства).
                EmptyStateView(systemImage: "questionmark.circle", title: "Упражнение не найдено")
            }
        }
        .navigationTitle("Упражнение")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert($vm.deleteError)
    }

    private func content(_ exercise: Exercise) -> some View {
        List {
            Section {
                Text(exercise.name)
                    .font(Theme.Font.title)
                    .foregroundStyle(Theme.Palette.primary)
                LabeledContent("Тип", value: vm.typeName(for: exercise.typeOfExerciseId))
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

            if !exercise.isGlobal {
                Section {
                    NavigationLink {
                        CreateExerciseView(vm: ExerciseFormVM(mode: .edit(exercise), parent: vm))
                    } label: {
                        Label("Редактировать", systemImage: "pencil")
                            .frame(minHeight: Theme.Size.minTapTarget)
                    }
                    Button(role: .destructive) {
                        isDeleteConfirmationPresented = true
                    } label: {
                        HStack {
                            Label("Удалить", systemImage: "trash")
                            Spacer()
                            if vm.isDeleting {
                                ProgressView()
                            }
                        }
                        .frame(minHeight: Theme.Size.minTapTarget)
                    }
                    .disabled(vm.isDeleting)
                }
            }
        }
        .listStyle(.insetGrouped)
        .alert("Удалить упражнение?", isPresented: $isDeleteConfirmationPresented) {
            Button("Удалить", role: .destructive) {
                Task {
                    // Успех закрывает экран: VM сбрасывает selectedExerciseID.
                    if await vm.delete(exercise) {
                        HapticEngine.warning()
                    }
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("«\(exercise.name)» будет удалено без возможности восстановления.")
        }
    }
}
